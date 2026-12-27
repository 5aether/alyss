#!/usr/bin/env bash
# GNOME Keyring and Seahorse for keyring management. Skwir, portals and other
# apps use the same keyring.
set -euo pipefail

dnf5 install -y --setopt=install_weak_deps=False \
    gnome-keyring gnome-keyring-pam libsecret seahorse

for package in gnome-keyring gnome-keyring-pam libsecret seahorse; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done
for tool in gnome-keyring-daemon seahorse; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${tool}" >&2
        exit 1
    fi
done
