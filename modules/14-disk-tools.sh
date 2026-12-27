#!/usr/bin/env bash
# Graphical disk management tools for every user.
set -euo pipefail

# GParted needs a PolicyKit authentication agent. Use the small LXDE agent so
# dnf does not pull in GNOME Shell and GDM to satisfy that requirement.
dnf5 install -y --setopt=install_weak_deps=False lxpolkit gparted gnome-disk-utility

for package in lxpolkit gparted gnome-disk-utility; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done
for tool in gparted gnome-disks lxpolkit; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${tool}" >&2
        exit 1
    fi
done

# GNOME Disks is the only GNOME desktop package. Fail if GNOME Shell or GDM
# was pulled in as a dependency.
for package in gdm gnome-shell gnome-shell-common gnome-control-center \
    gnome-session gnome-settings-daemon evolution-data-server; do
    if rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: unexpected GNOME package installed: ${package}" >&2
        exit 1
    fi
done
