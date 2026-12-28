#!/usr/bin/env bash
# Install Content Manager and Custom Shaders Patch 0.3.1 for Assetto Corsa.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/gaming-common.sh

banner "Alyss Content Manager setup" \
    "Content Manager, Custom Shaders Patch 0.3.1 and .NET Framework 4.8 for Assetto Corsa."

step "Checks"
find_steam_or_fail
ok "Steam: $STEAM"
check_ac_or_fail

# Keep the No Hesi Launcher start option when No Hesi is installed too.
prev_launch=""
prev_launch=$(get_steam_launch_options || true)
keep_nohesi=0
[[ $prev_launch == *nohesi-launcher* ]] && keep_nohesi=1

step "Assetto Corsa prefix"
if prefix_present; then
    warn "The Assetto Corsa prefix already exists: $PFX"
    note "Content Manager needs a clean prefix to work without problems."
    if ! ask_yes_no "Delete the Assetto Corsa prefix now?"; then
        printf '\nStopped. Nothing was changed.\n'
        exit 0
    fi
    close_steam || exit 1
    delete_prefix || exit 1
else
    note "The Assetto Corsa prefix does not exist yet. Steam creates it on the first start."
fi

step "Steam Proton"
install_geproton

step "Steam settings for the first start"
if ! apply_steam_settings "" 0; then
    warn "Choose $PROTON_TOOL for Assetto Corsa in Steam: Properties > Compatibility."
fi

step "First start of Assetto Corsa"
wait_for_steam_prefix

status=0

step "Prefix files"
install_d3dcompiler || status=1

step ".NET Framework"
install_dotnet || status=1

step "Content Manager"
install_cm || status=1

step "Custom Shaders Patch 0.3.1"
install_csp || status=1

step "Commands, menu entries and desktop shortcut"
install_user_scripts --content-manager-only --desktop

step "Steam settings"
if [[ $keep_nohesi == 1 ]]; then
    # No Hesi Launcher was the Steam Play button before this setup.
    apply_steam_settings "$prev_launch" 0 || status=1
else
    apply_steam_settings "" 1 || status=1
fi

if [[ $status -eq 0 ]]; then
    cleanup_downloads
else
    warn "The downloads are kept in $CACHE so the next run resumes them."
fi
printf '\n%sContent Manager is ready.%s Start it from the app menu, the desktop shortcut or with: ac-content-manager\n' \
    "$A_GREEN" "$A_RESET"
if [[ $status -ne 0 ]]; then
    printf 'Some steps did not finish. Read the messages above and run this command again.\n' >&2
fi
exit "$status"
