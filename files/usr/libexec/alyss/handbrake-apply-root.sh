#!/usr/bin/bash
# Apply the Handbrake device choice as root: write /etc/handbrake.conf and the
# udev rule, reload udev and restart handbrake.service. Called with pkexec by
# setup-handbrake.sh.
set -euo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

if (( $# != 2 )); then
    echo "Usage: handbrake-apply-root.sh VENDOR_ID PRODUCT_ID" >&2
    exit 2
fi

vid="${1,,}"
pid="${2,,}"
if [[ ! $vid =~ ^[0-9a-f]{4}$ || ! $pid =~ ^[0-9a-f]{4}$ ]]; then
    err "The device ID must be two four-digit hex numbers, for example 1021 1888."
    exit 2
fi

# The bridge reads this file at start. The default stays 1021:1888 if it is
# missing, so the file only holds the selected device.
install -d -m 0755 /etc
cat > /etc/handbrake.conf <<EOF
# Handbrake USB device ID (VID:PID). Change it with: ujust setup-handbrake
DEVICE=${vid}:${pid}
EOF
chmod 0644 /etc/handbrake.conf

# The USB rule gives the session user access to the handbrake. The uinput and
# input lines keep /dev/uinput and the Handbrake joystick usable by games.
install -d -m 0755 /etc/udev/rules.d
cat > /etc/udev/rules.d/70-handbrake.rules <<EOF
# Handbrake USB device (${vid}:${pid}). Installed by: ujust setup-handbrake
SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="${vid}", ATTR{idProduct}=="${pid}", MODE="0660", TAG+="uaccess"
KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"
SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="Handbrake", TAG+="uaccess"
EOF
chmod 0644 /etc/udev/rules.d/70-handbrake.rules

# Load uinput now (it also loads at boot from /usr/lib/modules-load.d) and
# apply the rules without a reboot.
modprobe uinput >/dev/null 2>&1 || true
udevadm control --reload-rules
udevadm trigger --action=change --subsystem-match=usb
udevadm trigger --action=change --subsystem-match=misc --sysname-match=uinput
udevadm settle >/dev/null 2>&1 || true

systemctl restart handbrake.service
sleep 1
if systemctl is-active --quiet handbrake.service; then
    ok "Handbrake is ready for ${vid}:${pid}"
else
    fail "handbrake.service did not start. Check: journalctl -u handbrake.service"
fi
