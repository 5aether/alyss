#!/usr/bin/env bash
# Install the signed OGC kernel from Universal Blue. Both images use this
# kernel. The NVIDIA image adds the signed NVIDIA driver in module 16.
set -euo pipefail

if [[ "$(uname -m)" != "x86_64" ]]; then
    echo "ERROR: Universal Blue publishes the OGC kernel only for x86_64." >&2
    echo "Alyss requires the OGC kernel." >&2
    exit 1
fi

KERNEL_RPMS=/akmods-kernel-rpms
UBLUE_ADDONS_RPMS=/akmods-addons
UBLUE_CERT=/etc/pki/akmods/certs/akmods-ublue.der

# Tools for the kernel install, Secure Boot and the EAC checks. They stay in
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
# Generated files such as initramfs.img are not owned by an RPM and stay in
# /usr/lib/modules after the kernel packages are removed. Remove them so only
# the OGC kernel modules remain.
find /usr/lib/modules -mindepth 1 -maxdepth 1 -exec rm -rf {} +

# The kernel post-install hook runs dracut, and dracut fails here because /tmp
# is a separate mount. Skip the hooks during the install and build the
# initramfs ourselves after the kernel is installed. Module 16 builds the
# initramfs again when it adds the NVIDIA modules.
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

# Install only the OGC kernel packages. kernel-devel is not needed in the image.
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

# /root is a symlink to /var/roothome in bootc images. Create the target so
# dracut can copy /root without an error.
install -d -m 0700 /var/roothome

# Build the module index and the initramfs for the OGC kernel.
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

# Easy Anti-Cheat needs the BPF LSM. Make sure the OGC kernel has it enabled.
kernel_config="/usr/lib/modules/${KERNEL_VERSION}/config"
if ! grep -q '^CONFIG_BPF_LSM=y' "${kernel_config}" ||
    ! grep -qE '^CONFIG_LSM="[^"]*bpf' "${kernel_config}"; then
    echo "ERROR: the OGC kernel does not enable the BPF LSM" >&2
    exit 1
fi

# Mark this build as the generic image. Module 16 changes the marker in the
# NVIDIA image.
install -d -m 0755 /usr/lib/alyss
printf 'generic\n' > /usr/lib/alyss/variant
chmod 0644 /usr/lib/alyss/variant

# Remove the temporary certificate. It must not be part of the image.
rm -f /tmp/ublue.pem
