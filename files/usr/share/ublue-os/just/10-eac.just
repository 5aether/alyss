# Check everything EAC needs for Fortnite (Easy Anti-Cheat Linux v2). Add --set-kargs to set missing kernel options, or --unset-kargs to remove them.
[group("gaming")]
[positional-arguments]
check-anticheat ACTION="":
    #!/usr/bin/pkexec /usr/bin/bash
    exec /usr/libexec/eac/check-anticheat.sh "$@"

# Enroll Universal Blue's Secure Boot key so Alyss can boot with Secure Boot on. The password is "universalblue".
[group("gaming")]
enroll-secure-boot-key:
    #!/usr/bin/bash
    set -uo pipefail
    KEY=/etc/pki/akmods/certs/akmods-ublue.der
    PASSWORD=universalblue
    if [[ ! -r $KEY ]]; then
        echo "Error: $KEY is missing. This command only works on Alyss." >&2
        exit 1
    fi
    echo "Universal Blue Secure Boot key:"
    openssl x509 -inform DER -in "$KEY" -noout -subject -fingerprint -sha256 2>/dev/null | sed 's/^/  /'
    echo
    if ! sudo mokutil --timeout -1; then
        echo "Error: could not run mokutil with root rights." >&2
        exit 1
    fi
    if ! printf '%s\n%s\n' "$PASSWORD" "$PASSWORD" | sudo mokutil --import "$KEY"; then
        echo "Error: could not import the key. Nothing was enrolled." >&2
        exit 1
    fi
    echo
    echo "Universal Blue's key is now pending enrollment."
    echo "1. Reboot the computer."
    echo "2. In MOK Manager, choose Enroll MOK, Continue, Yes."
    echo "3. Enter the password: ${PASSWORD}"
    echo "4. Enable Secure Boot in the firmware settings if it is off."
    echo "5. After Alyss starts, run: ujust check-anticheat"
