#!/usr/bin/env bash
# Install the signed NVIDIA open driver and its signed kernel modules in the
# NVIDIA image only. The generic image runs this script with NVIDIA=0 and must
# not contain NVIDIA modules.
set -euo pipefail

NVIDIA="${NVIDIA:-0}"
KERNEL_VERSION="$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}' kernel-core)"
MODULE_DIR="/usr/lib/modules/${KERNEL_VERSION}"

if [[ "${NVIDIA}" != 1 ]]; then
    if compgen -G "${MODULE_DIR}/extra/nvidia/*" >/dev/null; then
        echo "ERROR: the generic image must not contain NVIDIA modules" >&2
        exit 1
    fi
    exit 0
fi

AKMODS_RPMS=/akmods-rpms
UBLUE_CERT=/etc/pki/akmods/certs/akmods-ublue.der

# shellcheck source=/dev/null
. /usr/lib/os-release
FEDORA_VERSION="${VERSION_ID:?os-release has no VERSION_ID}"

# Check that a kernel module is signed with Universal Blue's MOK key. The
# signature is added to the end of the module file as PKCS#7 CMS data.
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

# The NVIDIA install script enables the ublue-os/staging Copr repo by name.
# The Copr plugin reads the system name from os-release, which is "alyss" here,
# but Copr only has Fedora chroots. Enable the Fedora chroot first.
dnf5 -y copr enable ublue-os/staging "fedora-${FEDORA_VERSION}-$(uname -m)"

# Use Universal Blue's install script to install the NVIDIA open driver and
# the signed modules that match the OGC kernel. The script runs with pipefail
# and checks repositories with `dnf5 repolist | grep -q`. When grep finds a
# match it closes the pipe early, dnf5 gets SIGPIPE and the check fails. The
# script then skips disabling RPM Fusion and tries to enable the staging Copr
# with the os-release name (alyss), which does not exist in Copr. Run a copy
# without pipefail so its repository checks work with RPM Fusion present.
install_script=/tmp/nvidia-install.sh
if ! grep -q '^set -ouex pipefail$' "${AKMODS_RPMS}/ublue-os/nvidia-install.sh"; then
    echo "ERROR: nvidia-install.sh changed; check the pipefail fix in module 16" >&2
    exit 1
fi
# The generic image ships mesa-vulkan-drivers-freeworld for the full codecs.
# The Universal Blue script requests Fedora's mesa-vulkan-drivers.i686, which
# conflicts with the installed freeworld i686 package. Use freeworld there too.
sed -e 's/^set -ouex pipefail$/set -ouex/' \
    -e 's/mesa-vulkan-drivers\.i686/mesa-vulkan-drivers-freeworld.i686/g' \
    "${AKMODS_RPMS}/ublue-os/nvidia-install.sh" > "$install_script"
AKMODNV_PATH="${AKMODS_RPMS}" IMAGE_NAME=alyss MULTILIB=1 \
    bash "$install_script"
rm -f "$install_script"

# The driver must be Universal Blue's signed build from the akmods image, not
# RPM Fusion's NVIDIA packages. RPM Fusion uses different package names.
if rpm -qa --qf '%{NAME}\n' | grep -E '^(akmod-nvidia|xorg-x11-drv-nvidia)' >/dev/null; then
    echo "ERROR: RPM Fusion NVIDIA packages are installed" >&2
    exit 1
fi
local_driver="$(rpm -qp --qf '%{VERSION}-%{RELEASE}' /akmods-rpms/nvidia/nvidia-driver-[0-9]*.x86_64.rpm | head -1)"
installed_driver="$(rpm -q --qf '%{VERSION}-%{RELEASE}' nvidia-driver)"
if [[ "${installed_driver}" != "${local_driver}" ]]; then
    echo "ERROR: nvidia-driver ${installed_driver} is not Universal Blue's ${local_driver}" >&2
    exit 1
fi
kmod_rpm="$(find /akmods-rpms/kmods -maxdepth 1 -name 'kmod-nvidia-*.rpm' | head -1)"
local_kmod="$(rpm -qp --qf '%{VERSION}-%{RELEASE}' "${kmod_rpm}")"
installed_kmod="$(rpm -q --qf '%{VERSION}-%{RELEASE}' kmod-nvidia)"
if [[ "${installed_kmod}" != "${local_kmod}" ]]; then
    echo "ERROR: kmod-nvidia ${installed_kmod} is not Universal Blue's ${local_kmod}" >&2
    exit 1
fi

# Build the module index and the initramfs again with the NVIDIA modules.
depmod -a "${KERNEL_VERSION}"
export DRACUT_NO_XATTR=1
dracut --no-hostonly --kver "${KERNEL_VERSION}" --reproducible --add ostree \
    --force "${MODULE_DIR}/initramfs.img"
chmod 0600 "${MODULE_DIR}/initramfs.img"

# Check that every NVIDIA module is signed with Universal Blue's key.
openssl x509 -inform DER -in "${UBLUE_CERT}" -out /tmp/ublue.pem
for name in nvidia nvidia-drm nvidia-modeset nvidia-peermem nvidia-uvm; do
    module="${MODULE_DIR}/extra/nvidia/${name}.ko.xz"
    if [[ ! -f "${module}" ]]; then
        echo "ERROR: missing NVIDIA module ${module}" >&2
        exit 1
    fi
    if ! verify_ublue_module "${module}" /tmp/ublue.pem; then
        echo "ERROR: ${module} is not signed with the Universal Blue key" >&2
        exit 1
    fi
done
rm -f /tmp/ublue.pem

# Mark this build as the NVIDIA image.
install -d -m 0755 /usr/lib/alyss
printf 'nvidia\n' > /usr/lib/alyss/variant
chmod 0644 /usr/lib/alyss/variant
