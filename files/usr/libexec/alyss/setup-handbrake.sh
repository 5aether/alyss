#!/usr/bin/env bash
# Set up a USB handbrake as a joystick named Handbrake. The joystick is always
# available from boot, even when the handbrake is not connected.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

banner "Alyss Handbrake setup" "Set up a USB handbrake as a joystick named Handbrake."
note "The joystick stays on from boot, even when the handbrake is not connected."

step "USB device"

usb_list=$(lsusb 2>/dev/null || true)
if [[ -z $usb_list ]]; then
    fail "lsusb did not work. Install usbutils and try again."
fi

device="${1:-}"
device="${device//[[:space:]]/}"
device="${device,,}"

if [[ -n $device ]]; then
    if [[ ! $device =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]]; then
        fail "The device ID must look like 1021:1888."
    fi
    if ! grep -qi "ID ${device}" <<<"$usb_list"; then
        fail "${device} is not in the USB device list. Connect the handbrake and check the ID."
    fi
else
    note "USB devices:"
    while IFS= read -r line; do
        printf '    %s%s%s\n' "$A_DIM" "$line" "$A_RESET"
    done <<<"$usb_list"
    while true; do
        printf '\n  %sType the ID of your handbrake (for example 1021:1888):%s ' "$A_BOLD" "$A_RESET"
        if ! read -r device; then
            printf '\n'
            note "Cancelled."
            exit 1
        fi
        device="${device//[[:space:]]/}"
        device="${device,,}"
        if [[ ! $device =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]]; then
            warn "That is not a device ID. Use four hex digits, a colon, then four hex digits."
            continue
        fi
        if grep -qi "ID ${device}" <<<"$usb_list"; then
            break
        fi
        warn "That ID is not in the USB list. Check the list and try again."
    done
fi

ok "Handbrake USB device: $device"
printf '  %sSet it up now?%s [Y/n] ' "$A_BOLD" "$A_RESET"
answer=""
read -r answer || answer="n"
if [[ ${answer,,} == n* ]]; then
    note "Cancelled. Nothing was changed."
    exit 0
fi

step "Apply the setup"
vid="${device%%:*}"
pid="${device##*:}"
if ! pkexec /usr/bin/env ALYSS_COLOR="$A_COLOR" ALYSS_ACCENT="$A_RGB" \
    /usr/libexec/alyss/handbrake-apply-root.sh "$vid" "$pid"; then
    fail "The setup did not finish. Read the message above and try again."
fi

sleep 1
if grep -qa 'Name="Handbrake"' /proc/bus/input/devices 2>/dev/null; then
    ok "The Handbrake joystick is active"
else
    warn "The rule is installed, but the Handbrake joystick is not visible yet."
    note "Check the service with: systemctl status handbrake.service"
fi
note "In Assetto Corsa open Options > Controls > Handbrake and pull the lever."
note "Choose Handbrake axis X. If the brake works backwards, turn on Invert."
