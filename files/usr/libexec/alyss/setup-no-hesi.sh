#!/usr/bin/env bash
# Install No Hesi Launcher, WebView2 and the fixes for Assetto Corsa.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/gaming-common.sh

banner "Alyss No Hesi setup" \
    "No Hesi Launcher, WebView2 and the fixes for Assetto Corsa."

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

step "Prefix registry"
setup_prefix_registry

step "WebView2 runtime"
install_webview2 || status=1

step "No Hesi Launcher"
install_launcher || status=1

step "Commands, menu entries and desktop shortcut"
install_user_scripts --desktop

step "d3dcompiler_47"
install_d3dcompiler || status=1

step "CSP cache"
if [[ -d "$GAME/cache" ]]; then
    if python3 "$NO_HESI_DIR/nh_repair.py" --game "$GAME"; then
        ok "The CSP cache is clean"
    else
        warn "The CSP cache has files to repair. Run nohesi-repair."
        status=1
    fi
else
    note "The CSP cache is not there yet. The launcher downloads its files on first start."
fi

step "Steam settings"
apply_steam_settings "$HOME/.local/bin/nohesi-launcher %command%" 0 || status=1

if [[ $status -eq 0 ]]; then
    cleanup_downloads
else
    warn "The downloads are kept in $CACHE so the next run resumes them."
fi
printf '\n%sNo Hesi Launcher is ready.%s Start it from the app menu, the desktop shortcut or with: nohesi-launcher\n' \
    "$A_GREEN" "$A_RESET"
printf 'Sign in with your No Hesi account. The launcher installs Custom Shaders Patch on first start.\n'
if [[ $status -ne 0 ]]; then
    printf 'Some steps did not finish. Read the messages above and run this command again.\n' >&2
fi
exit "$status"
