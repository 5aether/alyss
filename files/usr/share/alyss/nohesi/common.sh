# shellcheck shell=bash
# Shared by nohesi-launcher and ac-content-manager. Sourced, not run. The
# variables set here are used by those scripts, hence SC2034 (unused) is off.
# shellcheck disable=SC2034

APPID=244210

die() { echo "${0##*/}: $*" >&2; exit 1; }
warn() { echo "${0##*/}: warning: $*" >&2; }

# Settings from ~/.config/nohesi-linux/config: one NAME=value per line, '#'
# starts a comment. Each value is exported, unless the variable is already set
# in the environment (so "MANGOHUD=0 nohesi-launcher" overrides the file).
load_config() {
    local file="${XDG_CONFIG_HOME:-$HOME/.config}/nohesi-linux/config" key value
    [ -f "$file" ] || return 0
    while IFS='=' read -r key value || [ -n "$key" ]; do
        [[ $key =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || continue
        [[ $value =~ ^\"(.*)\"$ || $value =~ ^\'(.*)\'$ ]] && value=${BASH_REMATCH[1]}
        [ -n "${!key+set}" ] || export "$key=$value"
    done < "$file"
}

# Sets STEAM (Steam client folder), COMPAT and PFX (Assetto Corsa's Proton
# prefix) and GAME (Assetto Corsa folder). The game, and with it the prefix, can
# be in any Steam library, so they are looked up in libraryfolders.vdf.
find_game() {
    local d lib
    if [ -n "${STEAM_DIR:-}" ]; then
        STEAM=$STEAM_DIR
    else
        # ~/.steam/root links to the client folder for every native install,
        # including Debian's ~/.steam/debian-installation.
        for d in "$HOME/.steam/root" "$HOME/.steam/steam" "$HOME/.local/share/Steam"; do
            [ -d "$d/steamapps" ] && { STEAM=$(readlink -f "$d"); break; }
        done
    fi
    [ -d "$STEAM/steamapps" ] || die "Steam not found. Install native Steam (Flatpak is not supported) or set STEAM_DIR to the Steam folder."

    lib=$(awk -F'"' -v id="$APPID" '$2 == "path" {p = $4} $2 == id {print p; exit}' \
        "$STEAM/steamapps/libraryfolders.vdf" 2>/dev/null)
    [ -d "$lib/steamapps" ] || lib=$STEAM

    COMPAT="$lib/steamapps/compatdata/$APPID"
    if [ ! -d "$COMPAT/pfx" ] && [ -d "$STEAM/steamapps/compatdata/$APPID/pfx" ]; then
        COMPAT="$STEAM/steamapps/compatdata/$APPID"
    fi
    if [ -d "$COMPAT/pfx" ]; then
        PFX="$COMPAT/pfx"
    elif [ -n "${NO_HESI_ALLOW_NO_PREFIX:-}" ]; then
        # The setup commands need the game folder and the prefix path before
        # the prefix exists. Steam creates the prefix on the first start.
        PFX="$COMPAT/pfx"
    else
        die "Assetto Corsa's Proton prefix not found. Start Assetto Corsa from Steam once."
    fi
    GAME="$lib/steamapps/common/assettocorsa"

    # The steamapps folder of every library except the Steam folder,
    # colon-separated, for STEAM_COMPAT_LIBRARY_PATHS.
    LIBS=
    while IFS= read -r d; do
        [ "$(readlink -f "$d")" = "$(readlink -f "$STEAM")" ] || LIBS+="${LIBS:+:}$d/steamapps"
    done < <(awk -F'"' '$2 == "path" {print $4}' "$STEAM/steamapps/libraryfolders.vdf" 2>/dev/null)
    restore_z_drive
}

# Sets TOOL and PROTON. Alyss uses the newest installed GE-Proton release, so
# every program in the prefix shares one wineserver and the wintrust fix stays
# active. When no GE-Proton build is installed, fall back to the Proton build
# that last ran the prefix.
# Line 2 of config_info is that build's font folder. GE-Proton up to 11-3 also
# wrote its name to the version file; from 11-12 on that file holds a version
# number instead.
find_proton() {
    local latest
    TOOL=""
    latest=$(find "$STEAM/compatibilitytools.d" -mindepth 1 -maxdepth 1 -type d \
        -name 'GE-Proton*' -printf '%f\n' 2>/dev/null | sort -V | tail -1 || true)
    if [ -n "$latest" ]; then
        TOOL="$STEAM/compatibilitytools.d/$latest"
    fi
    if [ ! -x "$TOOL/proton" ]; then
        TOOL=$(sed -n '2s|/files/share/fonts/$||p' "$COMPAT/config_info" 2>/dev/null)
        [ -x "$TOOL/proton" ] || TOOL="$STEAM/compatibilitytools.d/$(cat "$COMPAT/version" 2>/dev/null)"
    fi
    PROTON="$TOOL/proton"
    [ -x "$PROTON" ] || die "Proton not found at: $PROTON. Start Assetto Corsa from Steam once with GE-Proton selected."
}

# Older Alyss images pointed Z: at drive_c/alyss-zroot to give Z: the free
# space of the game drive. That put a recursive link tree inside the prefix.
# Wine expects Z: to be /, and the game library is drive S: (from
# STEAM_COMPAT_INSTALL_PATH and STEAM_COMPAT_LIBRARY_PATHS). Put Z: back and
# remove the old folder.
restore_z_drive() {
    local farm="$PFX/drive_c/alyss-zroot"
    [ -n "${PFX:-}" ] && [ -d "$PFX/dosdevices" ] || return 0
    rm -rf "$farm"
    if [ "$(readlink "$PFX/dosdevices/z:" 2>/dev/null || true)" != / ]; then
        rm -f "$PFX/dosdevices/z:"
        ln -s / "$PFX/dosdevices/z:"
    fi
    return 0
}

# Content Manager and No Hesi Launcher use the running Steam client. Start
# Steam quietly when it is closed and wait until it is ready.
ensure_steam_running() {
    pgrep -u "$UID" -x steam >/dev/null 2>&1 && return 0
    command -v steam >/dev/null 2>&1 || {
        warn "Steam is not running. Start Steam and try again."
        return 1
    }
    echo "Starting Steam..." >&2
    steam -silent >/dev/null 2>&1 &
    local i
    for i in $(seq 1 40); do
        sleep 1
        if pgrep -u "$UID" -x steam >/dev/null 2>&1 &&
            pgrep -u "$UID" -f steamwebhelper >/dev/null 2>&1; then
            return 0
        fi
    done
    pgrep -u "$UID" -x steam >/dev/null 2>&1 || {
        warn "Steam did not start in time."
        return 1
    }
}

# Environment for "proton run" outside of Steam.
proton_env() {
    # The DOTNET_* variables are set system-wide by the Linux .NET SDK (for
    # example /etc/profile.d/dotnet.sh). The No Hesi Launcher is a Windows .NET
    # single-file app and inherits them: DOTNET_BUNDLE_EXTRACT_BASE_DIR then
    # points at a Linux path it cannot extract to, and the launcher exits with
    # code 1 before it shows a window.
    unset DOTNET_BUNDLE_EXTRACT_BASE_DIR DOTNET_ROOT DOTNET_TOOLS_PATH

    export STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM"
    # Proton's steam.exe rewrites C:\Program Files (x86)\Steam\steamapps\
    # libraryfolders.vdf on each start: the Steam folder, then the parent of
    # each steamapps folder in STEAM_COMPAT_LIBRARY_PATHS. Without that list the
    # No Hesi Launcher does not find Assetto Corsa in another library.
    [ -z "$LIBS" ] || export STEAM_COMPAT_LIBRARY_PATHS="$LIBS"
    export STEAM_COMPAT_DATA_PATH="$COMPAT"
    # Proton needs the game folder for its setup outside Steam. Without it
    # Content Manager stops on start with System.IO.FileLoadException.
    export STEAM_COMPAT_INSTALL_PATH="$GAME"
    export SteamAppId="$APPID" SteamGameId="$APPID" STEAM_COMPAT_APP_ID="$APPID"

    # Custom Shaders Patch is dwrite.dll in the Assetto Corsa folder. Wine only
    # loads it for acs.exe with this override; without it servers reject the
    # join with "server is running a different protocol".
    # Custom Shaders Patch compiles its shaders with d3dcompiler_47.dll. Wine's
    # built-in compiler fails on some of them (clouds.fx, pp_gamma.fx and the
    # Lua UI shaders): with Linear Color Space the picture is very dark and Lua
    # UIs such as No Hesi's do not show. With "n,b" Wine uses Microsoft's
    # d3dcompiler_47.dll that install.sh puts in the prefix's system32, and
    # falls back to its own if it is not there.
    export WINEDLLOVERRIDES="dwrite=n,b;d3dcompiler_47=n,b${WINEDLLOVERRIDES:+;$WINEDLLOVERRIDES}"

    # Wine 11's on-demand PDB reader omits public symbols from acs.pdb, so
    # Custom Shaders Patch cannot map acs.exe functions ("Failed to tweak
    # Assetto Corsa"). The old PDB reader returns all the symbols CSP needs.
    export WINE_DBGHELP_OLD_PDB=1
}

# Microsoft's d3dcompiler_47.dll compiles Custom Shaders Patch's shaders;
# Wine's built-in compiler fails on some of them (dark scene, missing Lua UIs).
# Copy it into the prefix's system32 when it is missing or when Wine's own copy
# is there (for example after a prefix reset). The DLL next to this script
# wins; otherwise the one that WebView2 brought into the prefix is used.
ensure_d3dcompiler() {
    local dst="$PFX/drive_c/windows/system32/d3dcompiler_47.dll" src="" here
    if [ -f "$dst" ] && [ ! -L "$dst" ] &&
        [ "$(stat -c %s "$dst" 2>/dev/null || echo 0)" -gt 1000000 ]; then
        return 0
    fi
    here=$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")
    if [ -f "$here/d3dcompiler_47.dll" ] &&
        [ "$(stat -c %s "$here/d3dcompiler_47.dll" 2>/dev/null || echo 0)" -gt 1000000 ]; then
        src="$here/d3dcompiler_47.dll"
    else
        src=$(find "$PFX/drive_c/Program Files (x86)/Microsoft/EdgeWebView" \
            "$PFX/drive_c/Program Files (x86)/Microsoft/EdgeCore" \
            -iname d3dcompiler_47.dll -size +1M -type f 2>/dev/null | sort -V | tail -1)
    fi
    if [ -z "$src" ]; then
        echo "d3dcompiler: Microsoft d3dcompiler_47.dll not found (WebView2 missing?)" >&2
        return 1
    fi
    mkdir -p "$(dirname "$dst")" || return 1
    if cp -f "$src" "$dst.nh-new" && mv -f "$dst.nh-new" "$dst"; then
        echo "d3dcompiler: copied Microsoft d3dcompiler_47.dll into the prefix" >&2
        return 0
    fi
    rm -f "$dst.nh-new"
    echo "d3dcompiler: could not copy $src to $dst" >&2
    return 1
}

# Custom Shaders Patch checks its signed dwrite.dll with wintrust's
# CryptSIPVerifyIndirectData. Wine's stub fails, so No Hesi shows the player as
# offline. A GE-Proton has no fix until the patched wintrust.dll is in it
# (wintrust-implement-cryptsipverifyindirectdata.patch). The marker string
# below is only in a patched build. If the Proton in use lacks it and a patched
# wintrust.dll sits next to this script, install that one and keep the stock
# file as wintrust.dll.orig. Builds that already include the fix are left alone.
ensure_wintrust() {
    local w="$TOOL/files/lib/wine/x86_64-windows/wintrust.dll" src="" here
    [ -f "$w" ] || return 0
    grep -qa 'unknown digest algorithm' "$w" && return 0
    case $TOOL in
        *GE-Proton*|*Proton-GE*) ;;
        *)
            echo "wintrust: $TOOL is not a GE-Proton; patch not applied" >&2
            return 1 ;;
    esac
    here=$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")
    if [ -f "$here/wintrust.dll" ] &&
        grep -qa 'unknown digest algorithm' "$here/wintrust.dll"; then
        src="$here/wintrust.dll"
    fi
    if [ -z "$src" ]; then
        echo "wintrust: patched wintrust.dll not found in $here" >&2
        return 1
    fi
    if [ ! -w "$(dirname "$w")" ]; then
        echo "wintrust: cannot write to $w" >&2
        return 1
    fi
    [ -f "$w.orig" ] || cp -p "$w" "$w.orig" 2>/dev/null || true
    if cp -f "$src" "$w.nh-new" && mv -f "$w.nh-new" "$w"; then
        echo "wintrust: CryptSIPVerifyIndirectData fix installed in $TOOL" >&2
        return 0
    fi
    rm -f "$w.nh-new"
    echo "wintrust: could not copy $src to $w" >&2
    return 1
}

# The launcher and Content Manager start acs.exe themselves, so Steam launch
# options (gamemoderun etc.) never apply. While acs.exe runs, this keeps the
# screen on and puts the game in GameMode. Only acs.exe is covered: an idle
# launcher does not keep the system awake. Sets WATCH to the watcher's PID.
# Each step is logged to stderr (the journal, when started from the menu), so a
# session without GameMode or with the screens sleeping can be traced.
watch_acs() {
    (
        echo "watch: started (pid $BASHPID)" >&2
        while sleep 5; do
            # Match the Windows path in the command line, not the process name:
            # CSP renames AC's main thread to "AC: main thread" seconds after
            # start, which also renames the process, so "pgrep -x acs.exe"
            # misses it after that.
            pid=$(pgrep -u "$UID" -f '^[A-Za-z]:\\.*\\acs\.exe( |$)' | head -1)
            [ -n "$pid" ] || continue
            echo "watch: acs.exe pid $pid found" >&2
            if command -v gamemoded >/dev/null; then
                echo "watch: gamemoded: $(gamemoded -r"$pid" 2>&1 | tr '\n' ' ')" >&2
            fi
            if command -v kde-inhibit >/dev/null; then
                kde-inhibit --power --screenSaver tail --pid="$pid" -f /dev/null
            elif command -v systemd-inhibit >/dev/null; then
                systemd-inhibit --what=idle:sleep --who="${0##*/}" \
                    --why="Assetto Corsa is running" tail --pid="$pid" -f /dev/null
            fi
            echo "watch: inhibit for pid $pid ended (rc $?)" >&2
            # If the inhibitor failed to start, wait here instead of
            # registering the same game again every 5 seconds.
            tail --pid="$pid" -f /dev/null
        done
    ) &
    WATCH=$!
}

# Runs a Windows program with Proton and the acs.exe watcher, and exits with
# its exit code.
run_with_watch() {
    local status
    watch_acs
    "$PROTON" run "$@"
    status=$?
    kill "$WATCH" 2>/dev/null
    exit $status
}
