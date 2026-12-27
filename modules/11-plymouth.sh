#!/usr/bin/env bash
# Install Plymouth with an Alyss boot splash: the spinner animation with the
# AlyssLinux logo below it. Module 15 builds the initramfs with Plymouth.
set -euo pipefail

dnf5 install -y --setopt=install_weak_deps=False plymouth plymouth-theme-spinner

theme_dir=/usr/share/plymouth/themes/alyss
spinner_dir=/usr/share/plymouth/themes/spinner
if [[ ! -d ${spinner_dir} ]]; then
    echo "ERROR: the plymouth spinner theme is missing" >&2
    exit 1
fi

install -d -m 0755 "${theme_dir}"
# Reuse Fedora's spinner frames, but not its watermark.
for asset in "${spinner_dir}"/*.png; do
    [[ -e ${asset} ]] || continue
    [[ $(basename "${asset}") == watermark.png ]] && continue
    install -m 0644 "${asset}" "${theme_dir}/"
done
install -m 0644 /ctx/files/usr/share/plymouth/themes/alyss/alyss.plymouth "${theme_dir}/alyss.plymouth"
install -m 0644 /ctx/files/usr/share/plymouth/themes/alyss/watermark.png "${theme_dir}/watermark.png"

install -d -m 0755 /etc/plymouth
printf '%s\n' '[Daemon]' 'Theme=alyss' 'ShowDelay=0' 'UseSimpledrm=1' > /etc/plymouth/plymouthd.conf

# Dracut reads this file when it builds a generic (non-hostonly) initramfs.
# UseSimpledrm=1 makes Plymouth show on the early simple framebuffer right
# away. Without it, dracut adds every GPU driver and NVIDIA firmware to the
# initramfs, which makes the image much larger and delays the splash.
plymouth_defaults=/usr/share/plymouth/plymouthd.defaults
if [[ -f ${plymouth_defaults} ]]; then
    sed -i '/^UseSimpledrm=/d' "${plymouth_defaults}"
fi
printf '%s\n' '[Daemon]' 'UseSimpledrm=1' >> "${plymouth_defaults}"

# Include Plymouth in the initramfs that module 15 builds. Network modules are
# not needed in the initramfs for a local desktop boot; omitting them removes
# network drivers and NetworkManager from the initramfs and speeds up boot.
install -d -m 0755 /usr/lib/dracut/dracut.conf.d
printf '%s\n' \
    'add_dracutmodules+=" plymouth "' \
    'omit_dracutmodules+=" network-manager network-legacy network "' \
    > /usr/lib/dracut/dracut.conf.d/90-alyss-plymouth.conf

for path in "${theme_dir}/alyss.plymouth" "${theme_dir}/watermark.png" /etc/plymouth/plymouthd.conf; do
    if [[ ! -s ${path} ]]; then
        echo "ERROR: missing Plymouth file: ${path}" >&2
        exit 1
    fi
done
if ! compgen -G '/usr/lib/dracut/modules.d/*plymouth' >/dev/null; then
    echo "ERROR: the dracut plymouth module is missing" >&2
    exit 1
fi
if ! grep -q '^UseSimpledrm=1$' "${plymouth_defaults}"; then
    echo "ERROR: Plymouth is not set to use the simple framebuffer" >&2
    exit 1
fi
if ! grep -q 'omit_dracutmodules' /usr/lib/dracut/dracut.conf.d/90-alyss-plymouth.conf; then
    echo "ERROR: the dracut Plymouth config is incomplete" >&2
    exit 1
fi
