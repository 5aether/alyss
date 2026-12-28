#!/usr/bin/env bash
# Change the hostname everywhere: the running system, /etc/hostname and
# /etc/hosts. The new name comes as an argument or is asked on the terminal.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

banner "Alyss hostname setup" "Change the hostname of this computer."

step "Checks"
if ! command -v hostnamectl >/dev/null 2>&1; then
    fail "hostnamectl was not found. This command only works on Alyss."
fi
if ! command -v sudo >/dev/null 2>&1; then
    fail "sudo is not installed."
fi
old=$(hostname)
ok "Current hostname: $old"

name=${1:-}
name=${name//[[:space:]]/}
if [[ -z $name ]]; then
    while true; do
        printf '  %sNew hostname:%s ' "$A_BOLD" "$A_RESET"
        if ! read -r name; then
            printf '\n'
            note "Cancelled. Nothing was changed."
            exit 0
        fi
        name=${name//[[:space:]]/}
        [[ -n $name ]] && break
        warn "Type a hostname, for example alyss-pc."
    done
fi

name_re='^[A-Za-z0-9]([A-Za-z0-9-]{0,62}[A-Za-z0-9])?$'
if (( ${#name} > 64 )) || [[ ! $name =~ $name_re ]]; then
    fail "Invalid hostname '${name}'. Use only letters, digits and hyphens, up to 64 characters, and do not start or end with a hyphen."
fi

step "Change the hostname"
note "$old -> $name"
if ! ask_yes_no "Change the hostname to $name?"; then
    printf '\n'
    note "Cancelled. Nothing was changed."
    exit 0
fi

cmd "sudo -v"
if ! sudo -v; then
    fail "sudo authentication failed. Nothing was changed."
fi

# hostnamectl cannot update /etc/hostname on Alyss, so write the static
# hostname there directly. The transient hostname changes the running system.
cmd "sudo tee /etc/hostname"
if ! printf '%s\n' "$name" | sudo tee /etc/hostname >/dev/null; then
    fail "Could not write /etc/hostname. Nothing was changed."
fi
cmd "hostnamectl set-hostname --transient $name"
if ! sudo hostnamectl set-hostname --transient "$name"; then
    if ! sudo hostname "$name"; then
        fail "Could not set the running hostname. /etc/hostname has $name, so it applies after a reboot."
    fi
fi
if [[ $(cat /etc/hostname 2>/dev/null) == "$name" ]]; then
    ok "/etc/hostname is $name"
fi

# /etc/hosts must resolve the hostname to 127.0.1.1.
hosts_new=$(python3 - "$name" <<'PY'
import sys

new = sys.argv[1]
path = "/etc/hosts"
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []
out = []
have = False
for line in lines:
    fields = line.split()
    if fields and not fields[0].startswith("#") and fields[0] == "127.0.1.1":
        if not have:
            out.append("127.0.1.1\t" + new)
            have = True
        continue
    out.append(line)
if not have:
    out.append("127.0.1.1\t" + new)
print("\n".join(out))
PY
) || fail "Could not prepare the /etc/hosts update."
if printf '%s\n' "$hosts_new" | sudo tee /etc/hosts >/dev/null; then
    ok "127.0.1.1 $name is in /etc/hosts"
else
    warn "Could not write /etc/hosts. Run this command again to fix it."
fi

now=$(hostname)
if [[ $now == "$name" ]]; then
    printf '\n%s✓ The hostname is now %s.%s\n' "$A_GREEN" "$name" "$A_RESET"
else
    warn "The running hostname is still $now. Reboot to apply $name."
fi
note "Open a new terminal to see the new name in the shell prompt."
