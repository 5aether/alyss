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

step "Assetto Corsa prefix"
needs_prefix=0
if prefix_present; then
    if prefix_ready && prefix_uses_latest_proton; then
        ok "Assetto Corsa prefix (244210): $PFX"
        ok "The prefix uses $PROTON_TOOL"
    else
        detected=""
        if prefix_ready; then
            detected=$(prefix_proton_tool || true)
        fi
        if [[ -n $detected ]]; then
            warn "The Assetto Corsa prefix was last used with $detected, not $PROTON_TOOL."
        else
            warn "The Assetto Corsa prefix is not ready: $PFX"
        fi
        note "No Hesi needs a prefix made with the latest GE-Proton ($PROTON_TOOL)."
        if ! ask_yes_no "Delete the old prefix and create a new one?"; then
            printf '\nStopped. Nothing was changed.\n'
            exit 0
        fi
        close_steam || exit 1
        delete_prefix || exit 1
        needs_prefix=1
    fi
else
    note "The Assetto Corsa prefix does not exist yet. Steam creates it on the first start."
    needs_prefix=1
fi

if [[ $needs_prefix == 1 ]]; then
    step "Steam settings for the first start"
    if ! apply_steam_settings "" 0; then
        warn "Choose $PROTON_TOOL for Assetto Corsa in Steam: Properties > Compatibility."
    fi
    step "First start of Assetto Corsa"
    wait_for_steam_prefix
fi

status=0

step "Prefix registry"
setup_prefix_registry

step "WebView2 runtime"
install_webview2 || status=1

step "No Hesi Launcher"
install_launcher || status=1

step "Commands, menu entries and desktop shortcut"
if grep -qa 'Content Manager' "$GAME/AssettoCorsa.exe" 2>/dev/null; then
    install_user_scripts --desktop
else
    install_user_scripts --no-hesi-only --desktop
fi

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
