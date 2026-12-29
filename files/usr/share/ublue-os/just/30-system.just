# Enroll Universal Blue's Secure Boot key so Alyss can boot with Secure Boot on. The password is "universalblue".
[group("system")]
enroll-secure-boot-key:
    #!/usr/bin/bash
    set -uo pipefail
    # shellcheck source=/dev/null
    . /usr/libexec/alyss/ui.sh
    banner "Alyss Secure Boot key" "Enroll Universal Blue's key so Alyss can boot with Secure Boot on."
    KEY=/etc/pki/akmods/certs/akmods-ublue.der
    PASSWORD=universalblue
    if [[ ! -r $KEY ]]; then
        fail "$KEY is missing. This command only works on Alyss."
    fi
    step "Universal Blue Secure Boot key"
    while IFS= read -r line; do
        note "$line"
    done <<< "$(openssl x509 -inform DER -in "$KEY" -noout -subject -fingerprint -sha256 2>/dev/null)"
    cmd "sudo mokutil --timeout -1"
    if ! sudo mokutil --timeout -1; then
        fail "Could not run mokutil with root rights."
    fi
    cmd "sudo mokutil --import $KEY"
    if ! printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | sudo mokutil --import "$KEY"; then
        fail "Could not import the key. Nothing was enrolled."
    fi
    ok "Universal Blue's key is pending enrollment"
    step "Next steps"
    note "1. Reboot the computer."
    note "2. In MOK Manager, choose Enroll MOK, Continue, Yes."
    note "3. Enter the password: ${PASSWORD}"
    note "4. Enable Secure Boot in the firmware settings if it is off."
    note "5. After Alyss starts, run: ujust check-anticheat"

# Set the kernel argument hid_apple.fnmode=2, so the F1-F12 keys of an Apple keyboard work as function keys. Reboot to apply it.
[group("system")]
set-fnmode:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/set-fnmode.sh

# Change the hostname everywhere: the running system, /etc/hostname and /etc/hosts. Give the new name, or the command asks for it.
[group("system")]
[positional-arguments]
set-hostname NAME="":
    #!/usr/bin/bash
    exec /usr/libexec/alyss/set-hostname.sh "$@"

# Configure the monitors of the Mandara greeter. It reads the current Niri outputs and lets you toggle and change every monitor setting.
[group("system")]
configure-greeter-monitors:
    #!/usr/bin/bash
    exec /usr/libexec/alyss/configure-greeter-monitors.sh
