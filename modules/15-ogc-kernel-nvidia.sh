#!/usr/bin/env bash
# Install the Open Gaming Collective (OGC) kernel and the NVIDIA open driver.
# Both are built and signed by Universal Blue. They come from one Universal Blue
# akmods image, so the NVIDIA modules always match the kernel.
set -euo pipefail

if [[ "$(uname -m)" != "x86_64" ]]; then
    echo "ERROR: Universal Blue publishes the OGC kernel and NVIDIA packages" >&2
    echo "for x86_64 only. Alyss requires the OGC kernel." >&2
    exit 1
fi

KERNEL_RPMS=/akmods-kernel-rpms
AKMODS_RPMS=/akmods-rpms
UBLUE_ADDONS_RPMS=/akmods-addons
UBLUE_CERT=/etc/pki/akmods/certs/akmods-ublue.der

# shellcheck source=/dev/null
. /usr/lib/os-release
FEDORA_VERSION="${VERSION_ID:?os-release has no VERSION_ID}"

# Check that a kernel module is signed with Universal Blue's MOK key.
# The signature is added to the end of the module file as PKCS#7 CMS data.
verify_ublue_module() {
    local module=$1 cert_pem=$2
    local tmp size sig_len signer_len key_id_len payload_len
    local -a footer=()
    tmp="$(mktemp -d)"
    if ! xz -dc "${module}" > "${tmp}/module.ko" 2>/dev/null; then
        rm -rf "${tmp}"
        return 1
    fi
    tail -c 28 "${tmp}/module.ko" > "${tmp}/trailer"
    if ! grep -qaFx '~Module signature appended~' "${tmp}/trailer"; then
        rm -rf "${tmp}"
        return 1
    fi
    tail -c 40 "${tmp}/module.ko" > "${tmp}/footer"
    read -r -a footer <<< "$(od -An -v -tu1 "${tmp}/footer" | tr '\n' ' ')"
    if (( ${#footer[@]} != 40 )); then
        rm -rf "${tmp}"
        return 1
    fi
    signer_len=${footer[3]}
    key_id_len=${footer[4]}
    sig_len=$(( (footer[8] << 24) | (footer[9] << 16) | (footer[10] << 8) | footer[11] ))
    size="$(stat -c '%s' "${tmp}/module.ko")"
    payload_len=$(( size - 40 - sig_len - signer_len - key_id_len ))
    if (( sig_len <= 0 || payload_len <= 0 )); then
        rm -rf "${tmp}"
        return 1
    fi
    head -c "${payload_len}" "${tmp}/module.ko" > "${tmp}/content"
    dd if="${tmp}/module.ko" of="${tmp}/signature.der" bs=1 \
        skip="${payload_len}" count="${sig_len}" status=none
    if ! openssl cms -verify -binary -inform DER -in "${tmp}/signature.der" \
        -content "${tmp}/content" -certfile "${cert_pem}" -nointern -noverify \
        -out /dev/null 2>/dev/null; then
        rm -rf "${tmp}"
        return 1
    fi
    rm -rf "${tmp}"
}

# Tools for the driver install, Secure Boot and the EAC checks. They stay in
# the image because `ujust check-anticheat` uses them.
dnf5 install -y --setopt=install_weak_deps=False \
    dnf5-plugins dracut kmod mokutil openssl policycoreutils sbsigntools \
    tpm2-tools xz

# Remove the Fedora kernel packages and install the signed OGC kernel.
mapfile -t old_kernels < <(
    rpm -qa --qf '%{NAME}\n' |
        grep -E '^kernel(-core|-modules|-modules-core|-modules-extra)?$' || true
)
if (( ${#old_kernels[@]} > 0 )); then
    dnf5 remove -y --no-autoremove "${old_kernels[@]}"
fi

# Install only the OGC kernel packages. kernel-devel is not needed in the image.
# The kernel post-install hook runs dracut, and dracut fails here because /tmp
# is a separate mount. Skip the hooks during the install and build the
# initramfs ourselves after the NVIDIA modules are installed.
kernel_install_dir=/usr/lib/kernel/install.d
backup_dir="$(mktemp -d)"
shimmed_hooks=()
for hook in 05-rpmostree.install 50-dracut.install; do
    if [[ -e "${kernel_install_dir}/${hook}" ]]; then
        mv "${kernel_install_dir}/${hook}" "${backup_dir}/${hook}"
        printf '%s\n' '#!/bin/sh' 'exit 0' > "${kernel_install_dir}/${hook}"
        chmod 0755 "${kernel_install_dir}/${hook}"
        shimmed_hooks+=("${hook}")
    fi
done
restore_kernel_hooks() {
    local hook
    for hook in "${shimmed_hooks[@]}"; do
        mv -f "${backup_dir}/${hook}" "${kernel_install_dir}/${hook}"
    done
    rm -rf "${backup_dir}"
}
trap restore_kernel_hooks EXIT

# Install the OGC kernel packages.
dnf5 install -y --setopt=installonly_limit=0 \
    "${KERNEL_RPMS}"/kernel-core-*.rpm \
    "${KERNEL_RPMS}"/kernel-modules-*.rpm \
    "${KERNEL_RPMS}"/kernel-[0-9]*.rpm

restore_kernel_hooks
trap - EXIT

# Make sure the OGC kernel is the only kernel in the image.
mapfile -t kernels < <(rpm -q --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core 2>/dev/null || true)
if (( ${#kernels[@]} != 1 )) || [[ "${kernels[0]}" != *-ogc* ]]; then
    echo "ERROR: expected the OGC kernel only, found: ${kernels[*]:-none}" >&2
    exit 1
fi
KERNEL_VERSION="$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"

mapfile -t module_dirs < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
if (( ${#module_dirs[@]} != 1 )) || [[ "${module_dirs[0]}" != "${KERNEL_VERSION}" ]]; then
    echo "ERROR: expected only kernel modules for ${KERNEL_VERSION}, found: ${module_dirs[*]:-none}" >&2
    exit 1
fi

# Install Universal Blue's public MOK key and support files.
dnf5 install -y "${UBLUE_ADDONS_RPMS}"/ublue-os-akmods-addons-*.rpm

# The NVIDIA install script enables the ublue-os/staging Copr repo by name.
# The Copr plugin reads the system name from os-release, which is "alyss" here,
# but Copr only has Fedora chroots. Enable the Fedora chroot first.
dnf5 -y copr enable ublue-os/staging "fedora-${FEDORA_VERSION}-$(uname -m)"

# Use Universal Blue's install script to install the NVIDIA open driver and
# the signed modules that match the OGC kernel.
AKMODNV_PATH="${AKMODS_RPMS}" IMAGE_NAME=alyss MULTILIB=1 \
    "${AKMODS_RPMS}/ublue-os/nvidia-install.sh"

# Build the module index and the initramfs for the OGC kernel with the NVIDIA modules.
depmod -a "${KERNEL_VERSION}"
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "${KERNEL_VERSION}" --reproducible --add ostree \
    --force "/usr/lib/modules/${KERNEL_VERSION}/initramfs.img"
chmod 0600 "/usr/lib/modules/${KERNEL_VERSION}/initramfs.img"

# Check that the kernel is signed with Universal Blue's key.
openssl x509 -inform DER -in "${UBLUE_CERT}" -out /tmp/ublue.pem
if ! sbverify --cert /tmp/ublue.pem "/usr/lib/modules/${KERNEL_VERSION}/vmlinuz"; then
    echo "ERROR: the OGC kernel is not signed with the Universal Blue key" >&2
    exit 1
fi

# Check that every NVIDIA module is signed with Universal Blue's key.
for name in nvidia nvidia-drm nvidia-modeset nvidia-peermem nvidia-uvm; do
    module="/usr/lib/modules/${KERNEL_VERSION}/extra/nvidia/${name}.ko.xz"
    if [[ ! -f "${module}" ]]; then
        echo "ERROR: missing NVIDIA module ${module}" >&2
        exit 1
    fi
    if ! verify_ublue_module "${module}" /tmp/ublue.pem; then
        echo "ERROR: ${module} is not signed with the Universal Blue key" >&2
        exit 1
    fi
done

# Easy Anti-Cheat needs the BPF LSM. Make sure the OGC kernel has it enabled.
kernel_config="/usr/lib/modules/${KERNEL_VERSION}/config"
if ! grep -q '^CONFIG_BPF_LSM=y' "${kernel_config}" ||
    ! grep -qE '^CONFIG_LSM="[^"]*bpf' "${kernel_config}"; then
    echo "ERROR: the OGC kernel does not enable the BPF LSM" >&2
    exit 1
fi

# Remove the temporary certificate. It must not be part of the image.
rm -f /tmp/ublue.pem
