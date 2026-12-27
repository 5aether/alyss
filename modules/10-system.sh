#!/usr/bin/env bash
# Base packages and services for every session: audio, networking, Bluetooth,
# power and disk tools, FUSE for AppImages, Flatpak, fonts and basic desktop
# tools. Keyring packages are installed in module 18.
set -euo pipefail

# Update every package from the Fedora repositories before installing Alyss
# packages. The daily build at 10:00 UTC always starts with the latest base.
dnf5 upgrade -y --refresh

# Keep only English glibc locale data. The bootc base has
# glibc-minimal-langpack, which has no en_US.UTF-8 locale. Install the English
# language pack and remove the large all-language package if it is present.
if rpm -q glibc-all-langpacks >/dev/null 2>&1; then
    dnf5 remove -y --no-autoremove glibc-all-langpacks
fi

dnf5 install -y --setopt=install_weak_deps=False \
    glibc-langpack-en \
    pipewire pipewire-utils pipewire-pulseaudio wireplumber \
    NetworkManager NetworkManager-openvpn NetworkManager-wifi wpa_supplicant iw \
    NetworkManager-wwan ModemManager NetworkManager-bluetooth bluez \
    accountsservice geoclue2 udisks2 libblockdev-lvm libblockdev-btrfs \
    e2fsprogs btrfs-progs xfsprogs dosfstools exfatprogs f2fs-tools \
    ntfs-3g ntfs-3g-system-compression cryptsetup lvm2 mdadm \
    samba samba-client cifs-utils nfs-utils \
    upower power-profiles-daemon i2c-tools \
    polkit \
    sound-theme-freedesktop \
    google-noto-sans-fonts google-noto-color-emoji-fonts \
    rsms-inter-fonts jetbrains-mono-fonts \
    fuse fuse-libs fuse3 fuse3-libs flatpak \
    python3 python3-gobject gdk-pixbuf2 libnotify usbutils libusb1 \
    just xdg-utils wl-clipboard fastfetch \
    xdg-user-dirs

# Keep the xdg-user-dirs-update command and its default folders, but remove
# the package so its autostart entry, service and translations are not shipped.
tmp=$(mktemp -d)
cp /usr/bin/xdg-user-dirs-update "$tmp/"
cp /etc/xdg/user-dirs.defaults /etc/xdg/user-dirs.conf "$tmp/"
dnf5 remove -y --no-autoremove xdg-user-dirs
install -D -m 0755 "$tmp/xdg-user-dirs-update" /usr/local/bin/xdg-user-dirs-update
install -D -m 0644 "$tmp/user-dirs.defaults" /etc/xdg/user-dirs.defaults
install -D -m 0644 "$tmp/user-dirs.conf" /etc/xdg/user-dirs.conf
rm -rf "$tmp"

# The image must be able to mount local disks and SMB/NFS shares out of the
# box. Fail the build if a package or key command is missing.
required_packages=(
    NetworkManager NetworkManager-wifi wpa_supplicant iw
    NetworkManager-wwan ModemManager NetworkManager-bluetooth
    udisks2 libblockdev-lvm libblockdev-btrfs
    e2fsprogs btrfs-progs xfsprogs dosfstools exfatprogs f2fs-tools
    ntfs-3g ntfs-3g-system-compression cryptsetup lvm2 mdadm
    samba samba-client cifs-utils nfs-utils
)
for package in "${required_packages[@]}"; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done

required_commands=(lsblk blkid findmnt udisksctl nmcli nm-online smbclient smbd mount.cifs wpa_supplicant notify-send xdg-user-dirs-update)
for cmd in "${required_commands[@]}"; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${cmd}" >&2
        exit 1
    fi
done

if rpm -q xdg-user-dirs >/dev/null 2>&1; then
    echo "ERROR: the xdg-user-dirs package is still installed" >&2
    exit 1
fi
