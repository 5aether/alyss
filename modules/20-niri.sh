#!/usr/bin/env bash
# Niri, its Wayland stack, portals and a few small tools for the session.
set -euo pipefail

# niri and xwayland-satellite come from the official Fedora repositories.
# xdg-desktop-portal-gnome provides screen sharing on niri.
dnf5 install -y --setopt=install_weak_deps=False \
    niri xwayland-satellite \
    xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk \
    mesa-dri-drivers mesa-vulkan-drivers mesa-libEGL vulkan-loader \
    foot
