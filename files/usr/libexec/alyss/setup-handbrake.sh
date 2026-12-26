#!/usr/bin/env bash
# Set up a USB handbrake as a joystick named Handbrake. The joystick is always
# available from boot, even when the handbrake is not connected.
set -uo pipefail

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

printf 'This sets up your USB handbrake as a joystick named Handbrake.\n'
printf 'The joystick stays on from boot, even when the handbrake is not connected.\n'
printf 'Pick your handbrake from the USB device list.\n'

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
    printf '\nUSB devices:\n%s\n' "$usb_list"
    while true; do
        printf '\nType the ID of your handbrake (for example 1021:1888): '
        if ! read -r device; then
            printf '\nCancelled.\n'
            exit 1
        fi
        device="${device//[[:space:]]/}"
        device="${device,,}"
        if [[ ! $device =~ ^[0-9a-f]{4}:[0-9a-f]{4}$ ]]; then
            printf 'That is not a device ID. Use four hex digits, a colon, then four hex digits.\n'
            continue
        fi
        if grep -qi "ID ${device}" <<<"$usb_list"; then
            break
        fi
        printf 'That ID is not in the USB list. Check the list and try again.\n'
    done
fi

printf '\nHandbrake will use the USB device %s.\n' "$device"
printf 'Set it up now? [Y/n] '
answer=""
read -r answer || answer="n"
if [[ ${answer,,} == n* ]]; then
    printf 'Cancelled.\n'
    exit 0
fi

vid="${device%%:*}"
pid="${device##*:}"
if ! pkexec /usr/libexec/alyss/handbrake-apply-root.sh "$vid" "$pid"; then
    fail "The setup did not finish. Read the message above and try again."
fi

sleep 1
if grep -qa 'Name="Handbrake"' /proc/bus/input/devices 2>/dev/null; then
    printf '\nDone. The Handbrake joystick is active.\n'
else
    printf '\nThe rule is installed, but the Handbrake joystick is not visible yet.\n'
    printf 'Check the service with: systemctl status handbrake.service\n'
fi
printf 'In Assetto Corsa open Options > Controls > Handbrake and pull the lever.\n'
printf 'Choose Handbrake axis X. If the brake works backwards, turn on Invert.\n'
