#!/usr/bin/env bash
# System packages and services shared by every session:
# audio, networking, Bluetooth, power/disk/user services used by Mandara Studio,
# keyring, fonts and basic desktop integration.
set -euo pipefail

dnf5 install -y --setopt=install_weak_deps=False \
    pipewire pipewire-utils pipewire-pulseaudio wireplumber \
    NetworkManager NetworkManager-openvpn bluez \
    accountsservice geoclue2 udisks2 upower power-profiles-daemon i2c-tools \
    gnome-keyring gnome-keyring-pam polkit \
    sound-theme-freedesktop \
    google-noto-sans-fonts google-noto-color-emoji-fonts \
    rsms-inter-fonts jetbrains-mono-fonts \
    xdg-utils wl-clipboard fastfetch
