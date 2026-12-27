#!/usr/bin/env bash
# Base packages and services for every session: audio, networking, Bluetooth,
# power and disk tools, keyring, FUSE for AppImages, Flatpak, fonts and basic
# desktop tools.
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
    NetworkManager NetworkManager-openvpn bluez \
    accountsservice geoclue2 udisks2 upower power-profiles-daemon i2c-tools \
    gnome-keyring gnome-keyring-pam polkit \
    sound-theme-freedesktop \
    google-noto-sans-fonts google-noto-color-emoji-fonts \
    rsms-inter-fonts jetbrains-mono-fonts \
    fuse fuse-libs fuse3 fuse3-libs flatpak \
    python3 usbutils libusb1 \
    just xdg-utils wl-clipboard fastfetch
