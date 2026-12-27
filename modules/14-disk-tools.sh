#!/usr/bin/env bash
# Graphical disk management tools for every user.
set -euo pipefail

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
