#!/usr/bin/env bash
# Graphical disk management tools for every user.
set -euo pipefail

# Mandara Shell already provides the PolicyKit authentication agent, so only
# the disk tools are installed here.
dnf5 install -y --setopt=install_weak_deps=False gparted gnome-disk-utility

for package in gparted gnome-disk-utility; do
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
    gnome-session gnome-settings-daemon evolution-data-server; do
    if rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: unexpected GNOME package installed: ${package}" >&2
        exit 1
    fi
done
