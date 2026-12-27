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
printf '%s\n' '[Daemon]' 'Theme=alyss' 'ShowDelay=0' > /etc/plymouth/plymouthd.conf

# Include Plymouth in the initramfs that module 15 builds.
install -d -m 0755 /usr/lib/dracut/dracut.conf.d
printf '%s\n' 'add_dracutmodules+=" plymouth "' > /usr/lib/dracut/dracut.conf.d/90-alyss-plymouth.conf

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
