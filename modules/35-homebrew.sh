#!/usr/bin/env bash
# Set up Homebrew from Universal Blue and enable its setup and update services.
set -euo pipefail

# Homebrew runtime dependencies only. Building formulae from source is done
# in a distrobox container, not on the host image.
dnf5 install -y --setopt=install_weak_deps=False \
    git file procps-ng zstd

for tool in curl git file ps zstd tar; do
    if ! command -v "${tool}" >/dev/null; then
        echo "ERROR: Homebrew needs ${tool}, but it is not installed" >&2
        exit 1
    fi
done

if [[ ! -f /usr/share/homebrew.tar.zst ]]; then
    echo "ERROR: Homebrew tarball is missing from the image" >&2
    exit 1
fi

# brew-setup unpacks Homebrew on first boot. The update timers stay masked:
# alyss-update runs brew update and brew upgrade when the user asks.
systemctl preset brew-setup.service
systemctl is-enabled brew-setup.service >/dev/null
for unit in brew-update.timer brew-upgrade.timer; do
    if [[ -e "/usr/lib/systemd/system/${unit}" || -e "/etc/systemd/system/${unit}" ]]; then
        systemctl mask "${unit}"
    fi
done
