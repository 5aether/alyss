#!/usr/bin/env bash
# Set the kernel argument hid_apple.fnmode=2 for the next boot, so the F1-F12
# keys of an Apple keyboard work as function keys. It also writes the value to
# the running kernel now, so a reboot is not needed to use it.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

KARG=hid_apple.fnmode=2
PARAM=/sys/module/hid_apple/parameters/fnmode

banner "Alyss fnmode setup" "Set hid_apple.fnmode=2 for Apple keyboards."

step "Checks"
if ! command -v rpm-ostree >/dev/null 2>&1; then
    fail "rpm-ostree was not found. This command only works on Alyss."
fi
ok "rpm-ostree is available"
if ! command -v sudo >/dev/null 2>&1; then
    fail "sudo is not installed."
fi
cmd "sudo -v"
if ! sudo -v; then
    fail "sudo authentication failed. Nothing was changed."
fi

step "Kernel argument for the next boot"
next=$(sudo rpm-ostree kargs 2>/dev/null) ||
    fail "Could not read the kernel arguments from rpm-ostree. Nothing was changed."

args=()
already=0
for arg in $next; do
    if [[ $arg == "$KARG" ]]; then
        already=1
    elif [[ $arg == hid_apple.fnmode=* ]]; then
        # One value only: remove an older fnmode kernel argument.
        args+=("--delete-if-present=$arg")
    fi
done
(( already )) || args+=("--append-if-missing=$KARG")

if (( ${#args[@]} == 0 )); then
    if grep -qw -- "$KARG" /proc/cmdline; then
        ok "$KARG is already set and active"
    else
        ok "$KARG is already set for the next boot"
    fi
else
    note "fnmode=2: the F1-F12 keys work as function keys. fnmode=1 gives media keys."
    cmd "rpm-ostree kargs ${args[*]}"
    if ! ask_yes_no "Set $KARG now?"; then
        printf '\n'
        note "Cancelled. Nothing was changed."
        exit 0
    fi
    if ! sudo rpm-ostree kargs "${args[@]}"; then
        fail "rpm-ostree could not change the kernel arguments. Nothing was changed."
    fi
    ok "$KARG is set for the next boot"
fi

step "Apply now without a reboot"
# The running kernel keeps the old value from the command line until reboot.
# Writing the module parameter applies the same value to this session.
if [[ ! -e $PARAM ]]; then
    sudo modprobe hid_apple >/dev/null 2>&1 || true
fi
if [[ ! -e $PARAM ]]; then
    warn "The hid_apple module is not available. The value applies after a reboot."
elif printf '2\n' | sudo tee "$PARAM" >/dev/null; then
    ok "fnmode is now $(sudo cat "$PARAM" | tr -d '[:space:]') in the running kernel"
    # The driver copies fnmode when a keyboard is probed. Bind the Apple HID
    # devices again so they read the new value now.
    for drv in /sys/bus/hid/drivers/apple /sys/bus/hid/drivers/hid_apple; do
        [[ -d $drv ]] || continue
        for dev in "$drv"/0003:05AC:* "$drv"/0005:05AC:*; do
            [[ -e $dev ]] || continue
            name=$(basename "$dev")
            printf '%s' "$name" | sudo tee "$drv/unbind" >/dev/null 2>&1 || true
            sleep 1
            printf '%s' "$name" | sudo tee "$drv/bind" >/dev/null 2>&1 || true
            sleep 1
            ok "Apple device $name reloaded"
        done
    done
else
    warn "Could not write $PARAM. The value applies after a reboot."
fi

printf '\n%s✓ A reboot keeps %s active.%s\n' "$A_GREEN" "$KARG" "$A_RESET"
