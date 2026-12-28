#!/usr/bin/bash
# Check if this system is ready for Easy Anti-Cheat Linux v2 (Fortnite).
# Run it with: ujust check-anticheat [--set-kargs | --unset-kargs]
# The ujust recipe runs this script as root with pkexec.
set -uo pipefail

# Colors and messages like alyss-update. The recipe passes the accent color
# from the user session in ALYSS_ACCENT.
# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

REQUIREMENTS_URL="https://www.easy.ac/support/articles#linux-setup"
# These are the signing keys that EAC Linux v2 accepts as well-known.
# Source: https://onlineservices.epicgames.com/news/introducing-easy-anti-cheat-linux-v2
WELL_KNOWN_KEYS='Canonical Ltd\. Master Certificate Authority|Fedora Secure Boot CA|Universal Blue|Debian Secure Boot CA|openSUSE Secure Boot CA|SUSE Linux Enterprise Secure Boot CA|Rocky Linux Secure Boot Root CA|Microsoft (Corporation )?UEFI CA|AlmaLinux Secure Boot CA'

UBLUE_CERT=/etc/pki/akmods/certs/akmods-ublue.der
VARIANT_FILE=/usr/lib/alyss/variant
VARIANT=generic
[[ -r $VARIANT_FILE ]] && VARIANT=$(<"$VARIANT_FILE")
KVER=$(uname -r)
KERNEL="/usr/lib/modules/${KVER}/vmlinuz"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

PASSED=0
FAILED=0
SKIPPED=0
detail() {
    [[ -n ${1:-} ]] && printf '       %s%s%s\n' "$A_DIM" "$1" "$A_RESET"
    return 0
}
pass() {
    printf '  %s✓%s %s\n' "$A_GREEN" "$A_RESET" "$1"
    detail "${2:-}"
    PASSED=$((PASSED + 1))
}
fail() {
    printf '  %s✗%s %s\n' "$A_RED" "$A_RESET" "$1"
    detail "${2:-}"
    FAILED=$((FAILED + 1))
}
skip() {
    printf '  %s!%s %s\n' "$A_YELLOW" "$A_RESET" "$1"
    detail "${2:-}"
    SKIPPED=$((SKIPPED + 1))
}
refuse() {
    printf '%s✗ Error:%s %s\n' "$A_RED" "$A_RESET" "$1" >&2
    exit 1
}

# Check that a kernel module is signed with Universal Blue's MOK key.
# The signature is added to the end of the module file as PKCS#7 CMS data.
verify_ublue_module() {
    local module=$1 cert_pem=$2
    local tmp size sig_len signer_len key_id_len payload_len
    local -a footer=()
    tmp=$(mktemp -d)
    if ! xz -dc "${module}" > "${tmp}/module.ko" 2>/dev/null; then
        rm -rf "${tmp}"
        return 1
    fi
    tail -c 28 "${tmp}/module.ko" > "${tmp}/trailer"
    if ! grep -qaFx '~Module signature appended~' "${tmp}/trailer"; then
        rm -rf "${tmp}"
        return 1
    fi
    tail -c 40 "${tmp}/module.ko" > "${tmp}/footer"
    read -r -a footer <<< "$(od -An -v -tu1 "${tmp}/footer" | tr '\n' ' ')"
    if (( ${#footer[@]} != 40 )); then
        rm -rf "${tmp}"
        return 1
    fi
    signer_len=${footer[3]}
    key_id_len=${footer[4]}
    sig_len=$(( (footer[8] << 24) | (footer[9] << 16) | (footer[10] << 8) | footer[11] ))
    size=$(stat -c '%s' "${tmp}/module.ko")
    payload_len=$(( size - 40 - sig_len - signer_len - key_id_len ))
    if (( sig_len <= 0 || payload_len <= 0 )); then
        rm -rf "${tmp}"
        return 1
    fi
    head -c "${payload_len}" "${tmp}/module.ko" > "${tmp}/content"
    dd if="${tmp}/module.ko" of="${tmp}/signature.der" bs=1 \
        skip="${payload_len}" count="${sig_len}" status=none
    if ! openssl cms -verify -binary -inform DER -in "${tmp}/signature.der" \
        -content "${tmp}/content" -certfile "${cert_pem}" -nointern -noverify \
        -out /dev/null 2>/dev/null; then
        rm -rf "${tmp}"
        return 1
    fi
    rm -rf "${tmp}"
}

CMDLINE=()
read -ra CMDLINE </proc/cmdline
has_karg() {
    local arg
    for arg in "${CMDLINE[@]}"; do
        [[ $arg == "$1" ]] && return 0
    done
    return 1
}

NEXT=()
next_has() {
    local arg
    for arg in "${NEXT[@]}"; do
        [[ $arg == "$1" ]] && return 0
    done
    return 1
}

SB_STATE=$(mokutil --sb-state 2>&1)
SECURE_BOOT=0
[[ $SB_STATE == *"SecureBoot enabled"* && $SB_STATE != *"validation is disabled"* ]] && SECURE_BOOT=1

# Kernel taint flags, or empty if they cannot be read. Flag 8192 means that an
# unsigned module was loaded.
TAINTED=$(cat /proc/sys/kernel/tainted 2>/dev/null)
[[ $TAINTED =~ ^[0-9]+$ ]] || TAINTED=""

UBLUE_PEM="${WORK}/ublue.pem"
UBLUE_PEM_OK=0
if openssl x509 -inform DER -in "$UBLUE_CERT" -out "$UBLUE_PEM" 2>/dev/null; then
    UBLUE_PEM_OK=1
fi

banner "Alyss Anti-cheat check" "Easy Anti-Cheat Linux v2 readiness check."
note "Requirements: ${REQUIREMENTS_URL}"

# --set-kargs and --unset-kargs run all checks first, then change the kernel
# options for the next boot.
ACTION=${1:-}
if [[ -n $ACTION && $ACTION != --set-kargs && $ACTION != --unset-kargs ]]; then
    refuse "Unknown option '${ACTION}'. Use --set-kargs, --unset-kargs, or no option to run the check."
fi
EAC_KARGS=(lockdown=integrity iommu.passthrough=0 intel_iommu=on sysctl.kernel.kexec_load_disabled=1)
CONFLICTING_KARGS=(iommu=pt iommu.passthrough=1 amd_iommu=pt lockdown=confidentiality)
# These options usually exist because the hardware has IOMMU problems, so
# --set-kargs never removes them.
IOMMU_OFF_KARGS=(iommu=off amd_iommu=off intel_iommu=off)
KARGS_FIX=()
KARGS_KEPT=()
IOMMU_OFF=()
REBOOT_PENDING=0

# Return why --set-kargs cannot run here, or nothing if it can.
set_kargs_blocker() {
    if (( ! SECURE_BOOT )); then
        echo "Secure Boot is off, and with it off lockdown stops Alyss's drivers, like NVIDIA's, from loading. Run 'ujust enroll-secure-boot-key', reboot, enable Secure Boot, then run this again."
    elif [[ -z $TAINTED ]] || (( TAINTED & 8192 )); then
        # Unsigned modules only load while signature checks are off. Lockdown
        # would block them after a reboot.
        echo "Unsigned kernel modules have been loaded during this boot, and lockdown would stop them from loading."
    fi
}

# Work out what --set-kargs or --unset-kargs ($1) would change and store the
# options in KARGS_FIX. They change the next boot's kernel options, so this
# reads them from rpm-ostree. It fails if rpm-ostree cannot show them. It also
# sets IOMMU_OFF for options that block --set-kargs, KARGS_KEPT for options
# --unset-kargs leaves for VFIO, and REBOOT_PENDING.
plan_kargs() {
    local action=${1:-} next_kargs arg next_set now_set vfio=0
    KARGS_FIX=()
    KARGS_KEPT=()
    IOMMU_OFF=()
    REBOOT_PENDING=0
    next_kargs=$(rpm-ostree kargs 2>/dev/null) || return 1
    read -ra NEXT <<<"$next_kargs"
    for arg in "${NEXT[@]}"; do
        [[ $arg == rd.driver.pre=vfio-pci || $arg == vfio_pci.ids=* ]] && vfio=1
    done
    # If the next boot has a different value than this boot, a reboot is still pending.
    for arg in "${EAC_KARGS[@]}" "${CONFLICTING_KARGS[@]}" "${IOMMU_OFF_KARGS[@]}"; do
        next_set=0
        now_set=0
        next_has "$arg" && next_set=1
        has_karg "$arg" && now_set=1
        (( next_set == now_set )) || REBOOT_PENDING=1
    done
    if [[ $action == --unset-kargs ]]; then
        for arg in "${EAC_KARGS[@]}"; do
            next_has "$arg" || continue
            # VFIO passthrough needs the IOMMU on, so leave it for setups that use it.
            if (( vfio )) && [[ $arg == intel_iommu=on ]]; then
                KARGS_KEPT+=("$arg")
            else
                KARGS_FIX+=("--delete-if-present=${arg}")
            fi
        done
        return 0
    fi
    for arg in "${IOMMU_OFF_KARGS[@]}"; do
        next_has "$arg" && IOMMU_OFF+=("$arg")
    done
    for arg in "${CONFLICTING_KARGS[@]}"; do
        next_has "$arg" && KARGS_FIX+=("--delete-if-present=${arg}")
    done
    for arg in "${EAC_KARGS[@]}"; do
        next_has "$arg" || KARGS_FIX+=("--append-if-missing=${arg}")
    done
    return 0
}

kargs_action() {
    local blocker prompt reboot_note=""
    echo
    if [[ $ACTION == --set-kargs ]]; then
        blocker=$(set_kargs_blocker)
        [[ -z $blocker ]] || refuse "Can't set EAC's kernel arguments. ${blocker}"
    fi
    plan_kargs "$ACTION" || refuse "Couldn't read the kernel arguments from rpm-ostree. Nothing was changed."
    if [[ $ACTION == --set-kargs ]] && (( ${#IOMMU_OFF[@]} )); then
        refuse "Can't set EAC's kernel arguments. The IOMMU is turned off with ${IOMMU_OFF[*]}, which is usually there because this hardware has trouble with it on. If you're sure it's safe, run 'rpm-ostree kargs$(printf ' --delete-if-present=%s' "${IOMMU_OFF[@]}")', reboot, then run this again."
    fi
    (( REBOOT_PENDING )) && reboot_note=" Reboot to apply the pending kernel arguments."
    (( ${#KARGS_KEPT[@]} )) && note "Keeping ${KARGS_KEPT[*]}, which VFIO passthrough needs."
    if (( ! ${#KARGS_FIX[@]} )); then
        if [[ $ACTION == --set-kargs ]]; then
            ok "EAC's kernel arguments are already set.${reboot_note}"
        elif (( ${#KARGS_KEPT[@]} )); then
            ok "None of EAC's other kernel arguments are set.${reboot_note}"
        else
            ok "None of EAC's kernel arguments are set.${reboot_note}"
        fi
        exit 0
    fi
    prompt="Set EAC's kernel arguments? [y/N] "
    [[ $ACTION == --unset-kargs ]] && prompt="Remove EAC's kernel arguments? EAC Linux v2 games won't run without them. [y/N] "
    cmd "rpm-ostree kargs ${KARGS_FIX[*]}"
    if [[ " ${KARGS_FIX[*]} " == *" --append-if-missing=lockdown=integrity "* ]]; then
        note "Lockdown also turns off hibernation, and blocks tools that write to /dev/mem, /dev/port or CPU registers, like undervolting and some fan control tools."
    fi
    printf '%s%s%s' "$A_BOLD" "$prompt" "$A_RESET"
    local reply=""
    read -r reply
    # When there is no terminal, print a newline after the prompt.
    [[ -t 0 ]] || echo
    if [[ ! ${reply,,} =~ ^y(es)?$ ]]; then
        note "Cancelled. Nothing was changed."
        exit 0
    fi
    rpm-ostree kargs "${KARGS_FIX[@]}" || refuse "rpm-ostree couldn't change the kernel arguments. Nothing was changed."
    ok "Done. Reboot to apply, then run 'ujust check-anticheat' to check."
    if [[ $ACTION == --set-kargs ]]; then
        note "If it doesn't boot, hold Shift or press Esc as it starts to open the boot menu, pick the previous entry, then run 'ujust check-anticheat --unset-kargs'."
    fi
    exit 0
}

# 1. Secure Boot is on and only uses well-known keys.
if (( SECURE_BOOT )); then
    pass "Secure Boot enabled"
else
    fail "Secure Boot enabled" "Enable Secure Boot in your BIOS (mokutil says: ${SB_STATE//$'\n'/ })"
    printf '       %s\n' "Before you enable it, run 'ujust enroll-secure-boot-key', reboot and enroll Universal Blue's key in MOK Manager, or Alyss won't boot."
    printf '       %s\n' "See the Secure Boot steps in the Alyss README for details."
fi

MOK_DIR="${WORK}/mok"
mkdir -p "$MOK_DIR"
# mokutil exits 0 when no keys are enrolled. It exits nonzero only when it cannot read them.
MOK_ERR=$(cd "$MOK_DIR" && mokutil --export 2>&1 >/dev/null)
MOK_STATUS=$?
UNKNOWN_MOKS=()
for der in "$MOK_DIR"/MOK-*.der; do
    [[ -e $der ]] || continue
    CERT=$(openssl x509 -inform DER -in "$der" -noout -subject -issuer 2>/dev/null)
    grep -Eq "$WELL_KNOWN_KEYS" <<<"$CERT" || UNKNOWN_MOKS+=("$der")
done

# 2. Only well-known Machine Owner Keys are enrolled.
if (( MOK_STATUS )); then
    fail "Only well-known Machine Owner Keys" "Couldn't read the enrolled keys (mokutil says: ${MOK_ERR//$'\n'/ })"
elif (( ${#UNKNOWN_MOKS[@]} )); then
    # Never tell the user to delete a key if the kernel, an EFI file or a loaded module uses it.
    cert_cn() {
        openssl x509 -inform DER -in "$1" -noout "$2" -nameopt multiline,utf8,-esc_msb 2>/dev/null | sed -n 's/^ *commonName *= *//p' | head -n1
    }
    ESP_DIR=/boot/efi/EFI
    mapfile -t BOOT_FILES < <(find "$ESP_DIR" -type f -iname '*.efi' 2>/dev/null)
    BOOT_READABLE=1
    [[ ${#BOOT_FILES[@]} -gt 0 && -r $KERNEL ]] || BOOT_READABLE=0
    BOOT_FILES+=("$KERNEL")
    declare -A SIGNED_MODULES=()
    while read -r mod _; do
        SIGNER=$(modinfo -F signer "$mod" 2>/dev/null)
        [[ -n $SIGNER ]] && SIGNED_MODULES[$SIGNER]+=" $mod"
    done </proc/modules

    # BOOT and fedora are the ESP folders for this system. Also include the entry
    # the firmware booted, because it may start one of them. If that is unknown,
    # treat every folder as ours.
    EFI_ENTRIES=$(efibootmgr 2>/dev/null)
    BOOT_CURRENT=$(sed -n 's/^BootCurrent: //p' <<<"$EFI_ENTRIES")
    CURRENT_ENTRY=""
    if [[ -n $BOOT_CURRENT ]]; then
        CURRENT_ENTRY=$(grep -E "^Boot${BOOT_CURRENT}[* ]" <<<"$EFI_ENTRIES" | grep -oiE '\\EFI\\[^\\]+' | head -n1)
        CURRENT_ENTRY=${CURRENT_ENTRY##*\\}
    fi

    KEY_LINES=()
    SAFE_KEYS=""
    SAFE_FILES=()
    OTHER_FILES=()
    for der in "${UNKNOWN_MOKS[@]}"; do
        FILE=${der##*/}
        NAME=$(cert_cn "$der" -subject)
        ISSUER=$(cert_cn "$der" -issuer)
        KEY="'${NAME:-unnamed}' (${FILE})"
        DN=$(openssl x509 -inform DER -in "$der" -noout -subject -nameopt compat 2>/dev/null)
        DN=${DN#subject=}
        if [[ -z $DN ]]; then
            KEY_LINES+=("${KEY}. It couldn't be read, so this system may need it to boot and it cannot be deleted.")
            continue
        fi
        SIGNS_KERNEL=0
        SIGNS_BOOTLOADER=0
        declare -A OTHER_ENTRIES=()
        for file in "${BOOT_FILES[@]}"; do
            # Do not use sbverify --cert here. It accepts any key for files with a built-in chain, like shim.
            sbverify --list "$file" 2>/dev/null | sed -E 's/^ *(- )?((subject|issuer): *)?//' | grep -Fx -- "$DN" >/dev/null || continue
            ENTRY=${file#"$ESP_DIR"/}
            ENTRY=${ENTRY%%/*}
            if [[ $file == "$KERNEL" ]]; then
                SIGNS_KERNEL=1
            elif [[ -z $CURRENT_ENTRY || ${ENTRY,,} == "${CURRENT_ENTRY,,}" || ${ENTRY,,} =~ ^(boot|fedora)$ ]]; then
                SIGNS_BOOTLOADER=1
            else
                OTHER_ENTRIES[$ENTRY]=1
            fi
        done
        # modinfo reports a module's signer from the certificate issuer, so check both names.
        DRIVERS=""
        [[ -n $NAME ]] && DRIVERS=${SIGNED_MODULES[$NAME]:-}
        [[ -n $ISSUER && $ISSUER != "$NAME" ]] && DRIVERS+=${SIGNED_MODULES[$ISSUER]:-}

        if (( SIGNS_KERNEL || SIGNS_BOOTLOADER )); then
            USES=()
            (( SIGNS_KERNEL )) && USES+=("the running kernel")
            (( SIGNS_BOOTLOADER )) && USES+=("this system's bootloader")
            [[ -n $DRIVERS ]] && USES+=("these drivers:${DRIVERS}")
            SIGNS=${USES[0]}
            (( ${#USES[@]} == 3 )) && SIGNS+=", ${USES[1]}"
            (( ${#USES[@]} > 1 )) && SIGNS+=" and ${USES[-1]}"
            KEY_LINES+=("${KEY}. It signs ${SIGNS}. This system may not boot without it, so it cannot be deleted.")
        elif [[ -n $DRIVERS ]]; then
            KEY_LINES+=("${KEY}. It signs these drivers, which won't load without it, so it cannot be deleted:${DRIVERS}.")
        elif (( ! BOOT_READABLE )); then
            KEY_LINES+=("${KEY}. Couldn't read the kernel and the EFI binaries in /boot/efi, so this system may need it to boot. Check what it signs before deleting it.")
        elif (( ${#OTHER_ENTRIES[@]} )); then
            KEY_LINES+=("${KEY}. It signs the bootloader for another boot entry (${!OTHER_ENTRIES[*]}). This system doesn't need it, but only delete it if you no longer use that entry.")
            OTHER_FILES+=("$FILE")
        else
            SAFE_KEYS+="${SAFE_KEYS:+, }${KEY}"
            SAFE_FILES+=("$FILE")
        fi
    done

    fail "Only well-known Machine Owner Keys"
    for line in "${KEY_LINES[@]}"; do
        printf '       %s\n' "Not well-known: ${line}"
    done
    EXPORT="run 'mokutil --export' in an empty directory"
    if (( ${#SAFE_FILES[@]} )); then
        THESE="These keys are"
        IT=them
        if (( ${#SAFE_FILES[@]} == 1 )); then
            THESE="This key is"
            IT=it
        fi
        printf '       %s\n' "Not well-known: ${SAFE_KEYS}. ${THESE} not used by the running kernel, any boot entry on this drive or any loaded driver, and may be safely deleted."
        printf '       %s\n' "To delete ${IT}, ${EXPORT}, then 'sudo mokutil --delete ${SAFE_FILES[*]}'.${OTHER_FILES[*]:+ Add ${OTHER_FILES[*]} for any boot entry you no longer use.}"
    elif (( ${#OTHER_FILES[@]} == 1 )); then
        printf '       %s\n' "If you no longer use that entry, ${EXPORT}, then 'sudo mokutil --delete ${OTHER_FILES[0]}'."
    elif (( ${#OTHER_FILES[@]} )); then
        printf '       %s\n' "For any of those entries you no longer use, ${EXPORT}, then 'sudo mokutil --delete' with its key: ${OTHER_FILES[*]}."
    fi
    if (( ${#SAFE_FILES[@]} + ${#OTHER_FILES[@]} )); then
        printf '       %s\n' "If asked for a password, use 'universalblue'. At next reboot, select 'Delete MOK' in the mokutil UEFI menu and enter 'universalblue' again."
    fi
else
    pass "Only well-known Machine Owner Keys"
fi

# 3. Universal Blue's key is enrolled.
ENROLLED_UB=0
UBLUE_FP=""
if [[ -r $UBLUE_CERT ]]; then
    UBLUE_FP=$(openssl x509 -inform DER -in "$UBLUE_CERT" -noout -fingerprint -sha256 2>/dev/null)
    for der in "$MOK_DIR"/MOK-*.der; do
        [[ -e $der ]] || continue
        MOK_FP=$(openssl x509 -inform DER -in "$der" -noout -fingerprint -sha256 2>/dev/null)
        [[ -n $MOK_FP && $MOK_FP == "$UBLUE_FP" ]] && ENROLLED_UB=1
    done
fi
if [[ ! -r $UBLUE_CERT ]]; then
    fail "Universal Blue Secure Boot key enrolled" "Couldn't read Universal Blue's key at ${UBLUE_CERT}"
elif (( MOK_STATUS )); then
    fail "Universal Blue Secure Boot key enrolled" "Couldn't read the enrolled keys (mokutil says: ${MOK_ERR//$'\n'/ })"
elif (( ENROLLED_UB )); then
    pass "Universal Blue Secure Boot key enrolled" "Fingerprint: ${UBLUE_FP#*=}"
else
    fail "Universal Blue Secure Boot key enrolled" "Universal Blue's key is not enrolled. Run 'ujust enroll-secure-boot-key', reboot, enroll the key in MOK Manager, then run this check again."
fi

# 4. TPM 2.0 is present.
if [[ $(cat /sys/class/tpm/tpm0/tpm_version_major 2>/dev/null) == 2 ]]; then
    pass "TPM 2.0"
elif [[ -e /sys/class/tpm/tpm0 ]]; then
    fail "TPM 2.0" "Found a TPM, but it isn't version 2.0"
else
    fail "TPM 2.0" "No TPM found. Enable it in your BIOS (often called fTPM, PTT or Security Device)"
fi

# 5. Measured boot is recorded.
EVENT_LOG=/sys/kernel/security/tpm0/binary_bios_measurements
if [[ ! -e $EVENT_LOG ]]; then
    fail "Measured boot" "No TPM boot measurements found"
else
    # GRUB measures into PCRs 8 and 9. systemd-boot and systemd-stub measure into 11 and 12.
    if ! PCRS=$(tpm2_eventlog "$EVENT_LOG" 2>/dev/null); then
        TPM_ERR=$(tpm2_eventlog "$EVENT_LOG" 2>&1 >/dev/null)
        # The first event in the log lists the PCR banks. tpm2_eventlog cannot replay the SM3_256 bank.
        read -ra HDR < <(od -An -v -tx1 -w4096 -N4096 "$EVENT_LOG" 2>/dev/null)
        SM3=0
        if [[ ${HDR[*]:32:16} == "53 70 65 63 20 49 44 20 45 76 65 6e 74 30 33 00" ]]; then
            for ((bank = 0; bank < 0x${HDR[56]:-0}; bank++)); do
                [[ ${HDR[60 + 4 * bank]:-}${HDR[61 + 4 * bank]:-} == 1200 ]] && SM3=1
            done
        fi
        if (( SM3 )); then
            fail "Measured boot" "The SM3_256 PCR bank is enabled, so the boot log can't be read. Disable SM3_256 in your UEFI's TPM settings, then reboot."
        else
            fail "Measured boot" "Couldn't read the TPM boot log (tpm2_eventlog says: ${TPM_ERR//$'\n'/ })"
        fi
    elif grep -Eq '^[[:space:]]*PCRIndex: (8|9|11|12)$' <<<"$PCRS"; then
        pass "Measured boot" "The boot manager recorded its measurements"
    else
        fail "Measured boot" "The firmware measured the boot, but the boot manager didn't"
    fi
fi

# 6. The running kernel is an OGC kernel.
if [[ $KVER == *-ogc* ]]; then
    pass "OGC kernel running" "Kernel ${KVER}"
else
    fail "OGC kernel running" "Running kernel is '${KVER}', not the OGC kernel. Reboot into the current Alyss deployment."
fi

# 7. The OGC kernel is the only kernel.
mapfile -t MODULE_DIRS < <(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null | sort)
if (( ${#MODULE_DIRS[@]} == 1 )) && [[ ${MODULE_DIRS[0]} == "$KVER" ]]; then
    pass "OGC kernel is the only kernel" "Only kernel modules for ${KVER} are installed"
elif (( ${#MODULE_DIRS[@]} == 0 )); then
    fail "OGC kernel is the only kernel" "No kernel modules found in /usr/lib/modules"
else
    fail "OGC kernel is the only kernel" "Found kernel modules for: ${MODULE_DIRS[*]}. Alyss must have only the OGC kernel."
fi

# 8. The kernel is signed with Universal Blue's well-known key.
if [[ ! -r $KERNEL ]]; then
    fail "Signed kernel" "Couldn't find the running kernel at $KERNEL"
# sbverify exits 0 for an unsigned kernel. It exits nonzero only when it cannot read the file.
elif ! SIGNERS=$(sbverify --list "$KERNEL" 2>&1); then
    fail "Signed kernel" "Couldn't read the kernel's signatures (sbverify says: ${SIGNERS//$'\n'/ })"
else
    SIGNER_CN=$(sed -n 's|^ *- subject: .*/CN=\([^/]*\).*|\1|p' <<<"$SIGNERS" | head -n1)
    if ! grep -q 'subject:' <<<"$SIGNERS"; then
        fail "Signed kernel" "Kernel ${KVER} is not signed"
    elif (( ! UBLUE_PEM_OK )) || ! sbverify --cert "$UBLUE_PEM" "$KERNEL" >/dev/null 2>&1; then
        fail "Signed kernel" "Kernel ${KVER} is not signed with Universal Blue's key (signer: '${SIGNER_CN:-unnamed}'). Alyss needs its signed OGC kernel."
    elif WELL_KNOWN_LINE=$(grep -Em1 "$WELL_KNOWN_KEYS" <<<"$SIGNERS"); then
        # A kernel can have more than one signature, so use the well-known one in the message.
        SIGNER_CN=$(sed -n 's|.*/CN=\([^/]*\).*|\1|p' <<<"$WELL_KNOWN_LINE" | head -n1)
        pass "Signed kernel" "Kernel ${KVER} is signed by '${SIGNER_CN:-Universal Blue}', a well-known key"
    else
        fail "Signed kernel" "Kernel ${KVER} is signed by '${SIGNER_CN:-unnamed}', which is not a well-known key"
    fi
fi

# 9. The NVIDIA modules are signed with Universal Blue's key. The generic
# image has no NVIDIA driver, so this check applies only to the NVIDIA image.
if [[ $VARIANT != nvidia ]]; then
    skip "Signed NVIDIA modules" "The generic image does not include the NVIDIA driver"
elif (( ! UBLUE_PEM_OK )); then
    fail "Signed NVIDIA modules" "Couldn't read Universal Blue's certificate at ${UBLUE_CERT}"
else
    missing=()
    bad=()
    for name in nvidia nvidia-drm nvidia-modeset nvidia-peermem nvidia-uvm; do
        module="/usr/lib/modules/${KVER}/extra/nvidia/${name}.ko.xz"
        if [[ ! -f $module ]]; then
            missing+=("$name")
        elif ! verify_ublue_module "$module" "$UBLUE_PEM"; then
            bad+=("$name")
        fi
    done
    if (( ${#missing[@]} )); then
        fail "Signed NVIDIA modules" "Missing NVIDIA modules: ${missing[*]}"
    elif (( ${#bad[@]} )); then
        fail "Signed NVIDIA modules" "NVIDIA modules not signed with Universal Blue's key: ${bad[*]}"
    else
        pass "Signed NVIDIA modules" "All 5 NVIDIA modules are signed by Universal Blue"
    fi
fi

# 10. All loaded kernel modules are signed.
UNSIGNED=()
MODULES=0
while read -r mod _; do
    MODULES=$((MODULES + 1))
    [[ $(cat "/sys/module/$mod/taint" 2>/dev/null) == *E* ]] && UNSIGNED+=("$mod")
done </proc/modules
# Alyss's drivers are signed with a key that is trusted only when Secure Boot is on, so enabling it is the fix.
if (( ! SECURE_BOOT )); then
    skip "Signed kernel modules" "Alyss's drivers are only trusted with Secure Boot on. See above."
elif (( ${#UNSIGNED[@]} )); then
    fail "Signed kernel modules" "Unsigned modules loaded: ${UNSIGNED[*]}"
elif [[ -z $TAINTED ]]; then
    fail "Signed kernel modules" "Couldn't read the kernel's taint flags from /proc/sys/kernel/tainted"
elif (( TAINTED & 8192 )); then
    fail "Signed kernel modules" "An unsigned module was loaded during this boot (reboot to clear)"
else
    pass "Signed kernel modules" "All ${MODULES} loaded modules are signed"
fi

# 11. IOMMU is on and passthrough is off.
# EAC wants iommu.passthrough=0 and intel_iommu=on on the kernel command line,
# on AMD too, not only as kernel defaults. The hints below only say what is
# missing, because --set-kargs sets the options.
PASSTHROUGH=()
for arg in iommu=pt iommu.passthrough=1 amd_iommu=pt; do
    has_karg "$arg" && PASSTHROUGH+=("$arg")
done
IOMMU_OFF_NOW=()
for arg in "${IOMMU_OFF_KARGS[@]}"; do
    has_karg "$arg" && IOMMU_OFF_NOW+=("$arg")
done
IOMMU_MISSING=0
for arg in iommu.passthrough=0 intel_iommu=on; do
    has_karg "$arg" || IOMMU_MISSING=1
done
DEFAULT_PASSTHROUGH=0
if ! has_karg iommu.passthrough=0 &&
    grep -q '^CONFIG_IOMMU_DEFAULT_PASSTHROUGH=y' "/usr/lib/modules/${KVER}/config" 2>/dev/null; then
    DEFAULT_PASSTHROUGH=1
fi
IOMMU_DEVICE=0
compgen -G '/sys/class/iommu/*' >/dev/null && IOMMU_DEVICE=1
if (( ${#IOMMU_OFF_NOW[@]} )); then
    # --set-kargs never removes these options, so this hint still shows a command.
    fail "IOMMU enabled, passthrough disabled" "The IOMMU is turned off with ${IOMMU_OFF_NOW[*]}, which is usually there because this hardware has trouble with it on. If you're sure it's safe, run 'rpm-ostree kargs$(printf ' --delete-if-present=%s' "${IOMMU_OFF_NOW[@]}")', reboot, then run this again."
elif (( ! IOMMU_DEVICE )) && grep -q GenuineIntel /proc/cpuinfo; then
    fail "IOMMU enabled, passthrough disabled" "Enable Intel VT-d in your BIOS"
elif (( ! IOMMU_DEVICE )); then
    fail "IOMMU enabled, passthrough disabled" "Enable AMD-Vi (IOMMU) in your BIOS"
elif (( ! ${#PASSTHROUGH[@]} && ! IOMMU_MISSING )); then
    pass "IOMMU enabled, passthrough disabled"
elif (( ${#PASSTHROUGH[@]} )); then
    fail "IOMMU enabled, passthrough disabled" "Passthrough is on (${PASSTHROUGH[*]})"
elif (( DEFAULT_PASSTHROUGH )); then
    fail "IOMMU enabled, passthrough disabled" "Passthrough is on by default in this kernel"
else
    fail "IOMMU enabled, passthrough disabled" "EAC needs iommu.passthrough=0 and intel_iommu=on on the kernel command line"
fi

# 12. Kernel lockdown is in integrity mode and comes from the kernel command line.
LOCKDOWN=$(sed -n 's/.*\[\(.*\)\].*/\1/p' /sys/kernel/security/lockdown 2>/dev/null)
# With Secure Boot off, the kernel ignores enrolled MOK keys. Lockdown then
# blocks modules it cannot verify, so Alyss's NVIDIA drivers would not load.
LOCKDOWN_NOTE=""
(( SECURE_BOOT )) || LOCKDOWN_NOTE=" Set up Secure Boot first. With Secure Boot off, lockdown stops Alyss's drivers, like NVIDIA's, from loading."
if [[ $LOCKDOWN == integrity ]] && has_karg lockdown=integrity; then
    pass "Kernel lockdown integrity mode" "Lockdown mode is 'integrity'"
elif [[ $LOCKDOWN == integrity ]]; then
    fail "Kernel lockdown integrity mode" "Lockdown mode is 'integrity', but EAC needs it set on the kernel command line."
elif [[ $LOCKDOWN == confidentiality ]]; then
    fail "Kernel lockdown integrity mode" "Lockdown mode is 'confidentiality', but EAC needs exactly 'integrity'.${LOCKDOWN_NOTE}"
else
    fail "Kernel lockdown integrity mode" "Lockdown mode is '${LOCKDOWN:-unavailable}'. EAC needs lockdown=integrity on the kernel command line.${LOCKDOWN_NOTE}"
fi

# 13. Kexec is disabled and the option is on the kernel command line.
# EAC fails if the kernel has no kexec sysctl.
KEXEC=$(cat /proc/sys/kernel/kexec_load_disabled 2>/dev/null)
if [[ -z $KEXEC ]]; then
    fail "Kexec disabled" "This kernel has no kexec_load_disabled sysctl, which EAC needs to read"
elif [[ $KEXEC == 1 ]] && has_karg sysctl.kernel.kexec_load_disabled=1; then
    pass "Kexec disabled"
elif [[ $KEXEC == 1 ]]; then
    fail "Kexec disabled" "Kexec is disabled, but EAC needs it disabled on the kernel command line"
else
    fail "Kexec disabled" "Kexec is enabled. EAC needs sysctl.kernel.kexec_load_disabled=1 on the kernel command line"
fi

# 14. The BPF LSM is active.
LSMS=$(cat /sys/kernel/security/lsm 2>/dev/null)
if [[ ,$LSMS, == *,bpf,* ]]; then
    pass "BPF LSM active"
elif [[ -z $LSMS ]]; then
    fail "BPF LSM active" "Couldn't read the active LSMs from /sys/kernel/security/lsm"
else
    # lsm= replaces the full default LSM list. Only suggest adding bpf to an lsm= line that already exists.
    LSM_ARGS=()
    for arg in "${CMDLINE[@]}"; do
        [[ $arg == lsm=* ]] && LSM_ARGS+=("$arg")
    done
    if (( ${#LSM_ARGS[@]} )); then
        fail "BPF LSM active" "Active LSMs: ${LSMS}. The lsm= kernel argument leaves out bpf"
    else
        fail "BPF LSM active" "Active LSMs: ${LSMS}. This kernel leaves bpf out of its default LSMs. Adding an lsm= kernel argument would replace that whole list, so this needs a kernel fix."
    fi
fi

echo
TOTAL=$((PASSED + FAILED + SKIPPED))
if (( FAILED )); then
    printf '%s✗ %s of %s checks failed.%s Fix the items above, then reboot and run 'ujust check-anticheat' again.\n' "$A_RED" "$FAILED" "$TOTAL" "$A_RESET"
    note "Kernel argument changes take effect after a reboot."
else
    printf '%s✓ All %s checks passed.%s This system meets the EAC Linux v2 requirements.\n' "$A_GREEN" "$TOTAL" "$A_RESET"
fi

if [[ -n $ACTION ]]; then
    kargs_action
fi
# Show the --set-kargs hint when it can change something here.
if [[ -z $(set_kargs_blocker) ]] && plan_kargs --set-kargs && (( ! ${#IOMMU_OFF[@]} )); then
    if (( ${#KARGS_FIX[@]} )); then
        echo
        echo "To set the kernel arguments EAC needs, run ${A_ACCENT}${A_BOLD}ujust check-anticheat --set-kargs${A_RESET}"
    elif (( REBOOT_PENDING )); then
        echo
        note "EAC's kernel arguments are set for the next boot. Reboot to apply them."
    fi
fi
