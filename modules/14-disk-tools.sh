#!/usr/bin/env bash
# Graphical disk management tools for every user.
set -euo pipefail

# Mandara Shell provides the PolicyKit authentication agent. gparted requires
# a package that provides PolicyKit-authentication-agent, so install the small
# marker package from the build stage instead of a second agent.
dnf5 install -y --setopt=install_weak_deps=False \
    /tmp/alyss-polkit-agent.rpm gparted gnome-disk-utility

for package in alyss-polkit-agent gparted gnome-disk-utility; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done
for tool in gparted gnome-disks; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${tool}" >&2
        exit 1
    fi
done

# GNOME Disks is the only GNOME desktop package. Fail if GNOME Shell or GDM
# was pulled in as a dependency.
for package in gdm gnome-shell gnome-shell-common gnome-control-center \
    gnome-session gnome-settings-daemon evolution-data-server lxpolkit; do
    if rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: unexpected package installed: ${package}" >&2
        exit 1
    fi
done
