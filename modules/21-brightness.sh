#!/usr/bin/env bash
# Display brightness: laptop backlight keys and DDC/CI for external monitors.
set -euo pipefail

# brightnessctl sets the backlight for laptop panels (the niri brightness keys).
# ddcutil sets external monitors over DDC/CI. It brings i2c-tools, the i2c-dev
# module load file and the udev rule that lets the active local user use the
# graphics card's i2c buses (TAG+="uaccess").
dnf5 install -y --setopt=install_weak_deps=False brightnessctl ddcutil

# Load i2c-dev at boot. The ddcutil and i2c-tools packages also do this, but
# Mandara Shell looks for this file in /etc for its external brightness check.
install -d -m 0755 /etc/modules-load.d
printf 'i2c-dev\n' > /etc/modules-load.d/i2c-dev.conf
chmod 0644 /etc/modules-load.d/i2c-dev.conf

# ddcutil's recommended options for DDC/CI over the NVIDIA driver's i2c buses.
install -D -m 0644 /usr/share/ddcutil/data/nvidia-i2c.conf \
    /etc/modprobe.d/nvidia-i2c.conf

for package in brightnessctl ddcutil i2c-tools; do
    if ! rpm -q "${package}" >/dev/null 2>&1; then
        echo "ERROR: missing package: ${package}" >&2
        exit 1
    fi
done
for cmd in brightnessctl ddcutil; do
    if ! command -v "${cmd}" >/dev/null 2>&1; then
        echo "ERROR: missing command: ${cmd}" >&2
        exit 1
    fi
done
for file in /usr/lib/udev/rules.d/60-ddcutil-i2c.rules \
    /usr/lib/modules-load.d/ddcutil.conf; do
    if [[ ! -f "${file}" ]]; then
        echo "ERROR: missing file: ${file}" >&2
        exit 1
    fi
done
