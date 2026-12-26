#!/usr/bin/env bash
# Set up Homebrew from Universal Blue and enable its setup and update services.
set -euo pipefail

# Packages Homebrew needs to run and build formulae.
dnf5 install -y --setopt=install_weak_deps=False \
    gcc gcc-c++ make patch pkgconf-pkg-config \
    git file procps-ng zstd

for tool in curl git gcc g++ make patch pkg-config file ps zstd tar; do
    if ! command -v "${tool}" >/dev/null; then
        echo "ERROR: Homebrew needs ${tool}, but it is not installed" >&2
        exit 1
    fi
done

if [[ ! -f /usr/share/homebrew.tar.zst ]]; then
    echo "ERROR: Homebrew tarball is missing from the image" >&2
    exit 1
fi

# brew-setup unpacks Homebrew on first boot. The timers update and upgrade it.
for unit in brew-setup.service brew-update.timer brew-upgrade.timer; do
    systemctl preset "${unit}"
    systemctl is-enabled "${unit}" >/dev/null
done
