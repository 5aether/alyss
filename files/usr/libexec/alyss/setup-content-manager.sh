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

step "Steam Proton"
install_geproton

if ! check_prefix_ready; then
    exit 1
fi
ensure_z_drive_setup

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
# AssettoCorsa.exe is Content Manager now, so Steam starts Content Manager
# directly. The Content Manager shortcut also opens Assetto Corsa in Steam.
apply_steam_settings "" 0 || status=1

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
