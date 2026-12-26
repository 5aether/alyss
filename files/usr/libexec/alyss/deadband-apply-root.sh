#!/usr/bin/bash
# Install Deadband's udev rules as root. Called with pkexec by
# setup-deadband.sh.
set -euo pipefail

if (( $# == 0 )); then
    echo "Usage: deadband-apply-root.sh RULE_FILE..." >&2
    exit 2
fi

install -d -m 0755 /etc/udev/rules.d
for src in "$@"; do
    name=$(basename "$src")
    case $name in
        70-gamesir.rules|70-deadband-*.rules) ;;
        *)
            echo "Error: unexpected rule file: $name" >&2
            exit 2
            ;;
    esac
    if [[ ! -s $src ]] || ! grep -q 'SUBSYSTEM==' "$src"; then
        echo "Error: the rule file is empty or not valid: $src" >&2
        exit 2
    fi
    install -m 0644 "$src" "/etc/udev/rules.d/$name"
    echo "Installed /etc/udev/rules.d/$name"
done

udevadm control --reload-rules
udevadm trigger --action=change --subsystem-match=hidraw
udevadm trigger --action=change --subsystem-match=usb
udevadm trigger --action=change --subsystem-match=input
udevadm settle >/dev/null 2>&1 || true
echo "Deadband device rules installed."
