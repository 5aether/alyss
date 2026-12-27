#!/usr/bin/env bash
# Install No Hesi Launcher, WebView2 and the fixes for Assetto Corsa.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/gaming-common.sh

printf 'This installs No Hesi Launcher and the files it needs for Assetto Corsa.\n'
printf 'It downloads the latest GE-Proton release, WebView2 and the launcher. Steam must be installed with Assetto Corsa.\n'

find_game_or_fail
ok "Assetto Corsa folder: $GAME"

step "Steam Proton"
install_geproton

step "Prefix registry"
setup_prefix_registry

step "WebView2 runtime"
status=0
install_webview2 || status=1

step "No Hesi Launcher"
install_launcher || status=1

step "Commands and menu entries"
install_user_scripts

step "d3dcompiler_47"
install_d3dcompiler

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

cleanup_downloads
printf '\nNo Hesi Launcher is ready. Start it from the app menu or with: nohesi-launcher\n'
printf 'Sign in with your No Hesi account. The launcher installs Custom Shaders Patch on first start.\n'
if [[ $status -ne 0 ]]; then
    printf 'Some steps did not finish. Read the messages above and run the command again.\n' >&2
fi
exit "$status"
