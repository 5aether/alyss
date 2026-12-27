#!/usr/bin/env bash
# Install Content Manager and Custom Shaders Patch 0.3.1 for Assetto Corsa.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/gaming-common.sh

printf 'This installs Content Manager and Custom Shaders Patch 0.3.1 for Assetto Corsa.\n'
printf 'It downloads the latest GE-Proton release and the files it needs. Steam must be installed with Assetto Corsa.\n'

find_game_or_fail
ok "Assetto Corsa folder: $GAME"

step "Steam Proton"
install_geproton

step "Prefix files"
install_d3dcompiler

step ".NET Framework"
install_dotnet

step "Content Manager"
install_cm

step "Custom Shaders Patch 0.3.1"
install_csp

step "Commands and menu entries"
install_user_scripts --content-manager-only

step "Steam settings"
status=0
apply_steam_settings "$HOME/.local/bin/ac-content-manager %command%" 1 || status=1

cleanup_downloads
printf '\nContent Manager is ready. Start it from the app menu or with: ac-content-manager\n'
if [[ $status -ne 0 ]]; then
    printf 'Close Steam and run this command again to finish the Steam settings.\n' >&2
fi
exit "$status"
