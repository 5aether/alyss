#!/usr/bin/env bash
# Distrobox and Podman for every user. DistroShelf is preinstalled as a Flatpak
# in module 40 and uses these host tools for its containers.
set -euo pipefail

dnf5 install -y distrobox podman skopeo

for package in distrobox podman skopeo; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done
for cmd in distrobox podman; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${cmd}" >&2
        exit 1
    fi
done
