# shellcheck shell=bash
# Helpers shared by the gaming setup commands. Sourced, not run.
NO_HESI_DIR=/usr/share/alyss/nohesi
# The newest installed GE-Proton release is used. install_geproton asks GitHub
# for the latest release and installs it when it is not there yet.
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/alyss-gaming"

# shellcheck source=/dev/null
. "$NO_HESI_DIR/common.sh"

# Colors and messages like alyss-update.
# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

# Find Steam and the Assetto Corsa folder found in libraryfolders.vdf. The
# prefix can be missing here; the setup asks the user to start Assetto Corsa
# from Steam and create it next.
find_steam_or_fail() {
    load_config
    if ! (NO_HESI_ALLOW_NO_PREFIX=1 find_game) >/dev/null 2>&1; then
        fail "Steam was not found. Install Steam and start it once."
    fi
    NO_HESI_ALLOW_NO_PREFIX=1 find_game
}

check_ac_or_fail() {
    if [[ ! -d $GAME ]]; then
        fail "Assetto Corsa is not installed in this Steam library: $GAME"
    fi
    if [[ ! -f $GAME/acs.exe && ! -f $GAME/AssettoCorsa.exe.Bak && ! -f $GAME/AssettoCorsa.exe.bak ]]; then
        fail "The Assetto Corsa files were not found in $GAME. Install Assetto Corsa from Steam."
    fi
    ok "Assetto Corsa: $GAME"
}

# Read the prefix paths again after the user started Assetto Corsa from Steam.
reload_paths() {
    NO_HESI_ALLOW_NO_PREFIX=1 find_game
}

# A prefix folder exists (complete or not).
prefix_present() {
    [[ -n ${COMPAT:-} && -d "$COMPAT/pfx" ]]
}

# Proton started in the prefix: the files a first start creates are there.
prefix_ready() {
    [[ -n ${PFX:-} && -f "$PFX/system.reg" && -d "$PFX/drive_c/windows/system32" &&
       -d "$PFX/drive_c/users/steamuser" ]]
}

# The Proton tool that last ran the prefix, from config_info line 2 (the font
# folder of the tool). Older GE-Proton builds wrote the tool name to version.
prefix_proton_tool() {
    local path="" ver=""
    if [[ -f $COMPAT/config_info ]]; then
        path=$(sed -n '2p' "$COMPAT/config_info" 2>/dev/null | tr -d '\r')
        path=${path%/files/share/fonts/}
        path=${path%/files/share/fonts}
        if [[ -n $path && $path == */* ]]; then
            basename "$path"
            return 0
        fi
    fi
    if [[ -f $COMPAT/version ]]; then
        ver=$(tr -d '\r\n' < "$COMPAT/version" 2>/dev/null)
        if [[ $ver == GE-Proton* || $ver == Proton-GE* ]]; then
            printf '%s\n' "$ver"
            return 0
        fi
    fi
    return 1
}

# True when the prefix was last used with the newest GE-Proton release.
prefix_uses_latest_proton() {
    local tool
    tool=$(prefix_proton_tool) || return 1
    [[ $tool == "$PROTON_TOOL" || $tool == "$PROTON_TOOL"-* ]]
}

delete_prefix() {
    if [[ -z ${COMPAT:-} || $COMPAT != */compatdata/$APPID ]]; then
        warn "The Assetto Corsa prefix folder was not found."
        return 1
    fi
    note "Deleting the Assetto Corsa prefix: $COMPAT"
    if ! rm -rf "$COMPAT"; then
        warn "Could not delete $COMPAT"
        return 1
    fi
    ok "The Assetto Corsa prefix is deleted. The game files are still there."
}

# Wait for the user to press Enter. "q" or "quit" stops the installer.
wait_enter() {
    local answer=""
    printf '  Press Enter when this is done (or type q to quit): '
    if ! read -r answer; then
        printf '\n'
        return 1
    fi
    case ${answer,,} in
        q|quit) return 1 ;;
    esac
    return 0
}

print_steam_launch_steps() {
    printf '\n  Do these steps now:\n'
    printf '    1. Open Steam.\n'
    printf '    2. Right-click Assetto Corsa, then click Properties, then Compatibility.\n'
    printf '    3. Select %s.\n' "$PROTON_TOOL"
    printf '    4. Click Play. Wait for the Assetto Corsa main menu.\n'
    printf '    5. Close the game. Then exit Steam completely (Steam > Exit).\n'
}

# The user creates the prefix with the newest GE-Proton in Steam. Wait until
# the prefix is ready and uses that GE-Proton.
wait_for_steam_prefix() {
    local detected
    while true; do
        print_steam_launch_steps
        if ! wait_enter; then
            printf '\nStopped. Run this command again when the prefix is ready.\n'
            exit 1
        fi
        reload_paths || fail "Steam or Assetto Corsa was not found."
        if ! prefix_ready; then
            warn "The Assetto Corsa prefix is not there yet: $PFX"
            note "Start Assetto Corsa from Steam, wait for the main menu, close the game and close Steam."
            continue
        fi
        if ! prefix_uses_latest_proton; then
            detected=$(prefix_proton_tool || true)
            warn "Steam started Assetto Corsa with ${detected:-another Proton}, not $PROTON_TOOL."
            note "In Steam, select $PROTON_TOOL for Assetto Corsa in Properties > Compatibility."
            continue
        fi
        ok "Assetto Corsa prefix (244210): $PFX"
        ok "The prefix uses $PROTON_TOOL"
        return 0
    done
}

latest_geproton_tag() {
    local url tag
    url=$(curl -fsSL --max-time 30 -o /dev/null -w '%{url_effective}' \
        "https://github.com/GloriousEggroll/proton-ge-custom/releases/latest" 2>/dev/null || true)
    tag="${url##*/}"
    if [[ -z $tag || $tag == "latest" || ! $tag =~ ^GE-Proton[0-9A-Za-z._-]+$ ]]; then
        return 1
    fi
    printf '%s\n' "$tag"
}

# Steam and Protontricks know a custom Proton by the internal name in its
# compatibilitytool.vdf (for example GE-Proton11-20-x86_64), not by the
# folder name (GE-Proton11-20).
proton_compat_name() {
    local name
    name=$(awk -F'"' '/"compat_tools"/ { found = 1; next }
        found && /^[[:space:]]*"[^"]+"/ { print $2; exit }' \
        "$TOOL/compatibilitytool.vdf" 2>/dev/null || true)
    if [[ -z $name ]]; then
        name="${PROTON_TOOL}-x86_64"
    fi
    printf '%s\n' "$name"
}

use_proton() {
    TOOL="$STEAM/compatibilitytools.d/$PROTON_TOOL"
    PROTON="$TOOL/proton"
}

nh_wine() { WINEPREFIX="$PFX" WINEDEBUG=-all "$TOOL/files/bin/wine" "$@"; }

# Proton outside Steam gives the program to its steam.exe bridge as a Unix
# path. The WebView2 and No Hesi installers open their own file with that path
# and fail ("File not found" / error 0x80040C01). A Unix current folder also
# shows up in Wine as a relative "unix\..." path that does not exist. Run the
# installer as a Z: path from the prefix user folder, like on Windows.
unix_to_win_path() {
    local p=$1
    if [[ $p == [A-Za-z]:* ]]; then
        printf '%s\n' "$p"
    else
        printf 'Z:%s\n' "${p//\//\\}"
    fi
}
nh_proton_run() {
    local exe=$1
    shift
    proton_env
    (
        cd "$PFX/drive_c/users/steamuser" 2>/dev/null || cd "$COMPAT" || exit 1
        "$PROTON" run "$(unix_to_win_path "$exe")" "$@"
    )
}

# Download a file to the cache. A partial file from an earlier run resumes.
download() {
    local url=$1 dest=$2
    mkdir -p "$(dirname "$dest")"
    if [[ -s $dest ]]; then
        return 0
    fi
    note "Downloading: $url"
    curl -fL --retry 3 -C - -o "$dest" "$url"
}

install_geproton() {
    local latest tool tgz url other
    if ! latest=$(latest_geproton_tag); then
        latest=$(find "$STEAM/compatibilitytools.d" -mindepth 1 -maxdepth 1 -type d \
            -name 'GE-Proton*' -printf '%f\n' 2>/dev/null | sort -V | tail -1 || true)
    fi
    if [[ -z $latest ]]; then
        fail "Could not find the latest GE-Proton release. Check the network connection."
    fi
    PROTON_TOOL="$latest"
    tool="$STEAM/compatibilitytools.d/$PROTON_TOOL"
    if [[ -x "$tool/proton" ]]; then
        ok "$PROTON_TOOL is already installed"
    else
        tgz="$CACHE/$PROTON_TOOL-x86_64.tar.gz"
        mkdir -p "$CACHE" "$STEAM/compatibilitytools.d"
        if [[ ! -s $tgz ]]; then
            url="https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$PROTON_TOOL/$PROTON_TOOL-x86_64.tar.gz"
            download "$url" "$tgz" || fail "Could not download $PROTON_TOOL."
        fi
        note "Extracting $PROTON_TOOL. This takes a few minutes."
        if ! tar -xzf "$tgz" -C "$STEAM/compatibilitytools.d"; then
            fail "Could not extract $PROTON_TOOL."
        fi
        if [[ ! -x "$tool/proton" ]]; then
            other=$(find "$STEAM/compatibilitytools.d" -mindepth 1 -maxdepth 1 -type d \
                -name "$PROTON_TOOL*" ! -path "$tool" 2>/dev/null | head -1)
            if [[ -n $other && -x "$other/proton" ]]; then
                mv "$other" "$tool"
            fi
        fi
        rm -f "$tgz"
        [[ -x "$tool/proton" ]] || fail "$PROTON_TOOL was not installed correctly."
        ok "$PROTON_TOOL installed"
    fi
    use_proton
    ensure_wintrust || true
    if grep -qa 'unknown digest algorithm' "$tool/files/lib/wine/x86_64-windows/wintrust.dll" 2>/dev/null; then
        ok "The wintrust fix is present in $PROTON_TOOL"
    else
        fail "The wintrust fix is missing from $PROTON_TOOL."
    fi
}

setup_prefix_registry() {
    local e rc=0
    for e in MicrosoftEdgeUpdate.exe MicrosoftEdgeUpdateSetup.exe \
        MicrosoftEdgeWebView2RuntimeInstallerX64.exe setup.exe msedgewebview2.exe; do
        nh_wine reg add "HKCU\\Software\\Wine\\AppDefaults\\$e" /v Version /d win10 /f >/dev/null 2>&1 || rc=1
    done
    nh_wine reg add "HKCU\\Software\\Wine\\AppDefaults\\NoHesiLauncher.exe" /v Version /d win11 /f >/dev/null 2>&1 || rc=1
    if [[ $rc -eq 0 ]]; then
        ok "The prefix runs WebView2 as Windows 10 and the launcher as Windows 11"
    else
        warn "The prefix registry could not be fully written"
    fi
}

webview2_dir() {
    local wv
    wv=$(find "$PFX/drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application" \
        -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' 2>/dev/null | sort -V | tail -1)
    if [[ -n $wv && -f "$wv/msedgewebview2.exe" ]]; then
        printf '%s\n' "$wv"
        return 0
    fi
    return 1
}

install_webview2() {
    local wvdir
    local exe="$CACHE/MicrosoftEdgeWebView2RuntimeInstallerX64.exe"
    local log="$CACHE/webview2-install.log"
    if wvdir=$(webview2_dir); then
        ok "The WebView2 runtime is already in the prefix ($(basename "$wvdir"))"
        return 0
    fi
    mkdir -p "$CACHE"
    if [[ ! -s $exe ]]; then
        note "Downloading the WebView2 runtime from Microsoft (about 150 MB)"
        download "https://go.microsoft.com/fwlink/?linkid=2124701" "$exe" ||
            fail "Could not download the WebView2 runtime."
    fi
    note "Installing the WebView2 runtime in the prefix. This takes 1 to 3 minutes."
    nh_proton_run "$exe" /silent /install >"$log" 2>&1 || true
    if wvdir=$(webview2_dir); then
        ok "The WebView2 runtime is installed ($(basename "$wvdir"))"
        rm -f "$exe"
        return 0
    fi
    warn "The WebView2 runtime was not installed automatically. Log: $log"
    warn "Run the installer again from the command line, see the README."
    return 1
}

install_launcher() {
    local dir="$PFX/drive_c/users/steamuser/AppData/Local/NoHesi Launcher"
    local exe="$dir/NoHesiLauncher.exe"
    local log="$CACHE/nohesi-install.log"
    local setup="$CACHE/NoHesiLauncher-Setup.exe"
    if [[ -f $exe ]]; then
        ok "No Hesi Launcher is already installed"
        return 0
    fi
    mkdir -p "$CACHE"
    if [[ ! -s $setup ]]; then
        note "Downloading No Hesi Launcher (about 105 MB)"
        download "https://cdn.nohesi.gg/assets/launcher/NoHesiLauncher-Setup.exe" "$setup" ||
            fail "Could not download No Hesi Launcher."
    fi
    note "Installing No Hesi Launcher in the prefix"
    nh_proton_run "$setup" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART >"$log" 2>&1 || true
    if [[ ! -f $exe ]]; then
        note "The silent install did not finish. The installer window will open."
        nh_proton_run "$setup" >"$log" 2>&1 || true
    fi
    if [[ -f $exe ]]; then
        ok "No Hesi Launcher is installed"
        rm -f "$setup"
        return 0
    fi
    warn "No Hesi Launcher was not installed (log: $log)."
    return 1
}

install_user_scripts() {
    if bash "$NO_HESI_DIR/install.sh" "$@"; then
        ok "Commands and menu entries are installed for this user"
    else
        fail "The command installer failed."
    fi
}

install_d3dcompiler() {
    local dst="$PFX/drive_c/windows/system32/d3dcompiler_47.dll"
    ensure_d3dcompiler || fail "Microsoft's d3dcompiler_47.dll could not be installed."
    if [[ -f $dst && ! -L $dst && $(stat -c %s "$dst" 2>/dev/null || echo 0) -gt 1000000 ]]; then
        ok "Microsoft d3dcompiler_47.dll is in the prefix"
    else
        fail "Microsoft d3dcompiler_47.dll is missing from the prefix."
    fi
}

# Content Manager needs the .NET Framework 4.5.2 or newer in the prefix.
# The registry Release value is 379893 for 4.5.2 and 528040 for 4.8.
dotnet_release() {
    nh_wine reg query 'HKLM\Software\Microsoft\NET Framework Setup\NDP\v4\Full' \
        /v Release 2>/dev/null | tr -d '\r' |
        awk '$1 == "Release" { print $NF; exit }'
}

# Wine writes a fake .NET registry key and stub mscoree.dll even without .NET.
# A real install has clr.dll in the .NET folder.
dotnet_installed() {
    local release
    release=$(dotnet_release) || return 1
    [[ -n $release ]] || return 1
    (( release >= 379893 )) || return 1
    [[ -s "$PFX/drive_c/windows/Microsoft.NET/Framework64/v4.0.30319/clr.dll" ||
       -s "$PFX/drive_c/windows/Microsoft.NET/Framework/v4.0.30319/clr.dll" ]]
}

# The .NET installers fail in a Proton prefix without these steps. Proton
# writes a fake .NET 4 key, so the installer stops. Proton also links Wine
# builtins into the prefix, and Windows Installer cannot overwrite the links.
prepare_dotnet_prefix() {
    local path
    nh_wine reg delete 'HKLM\Software\Microsoft\NET Framework Setup\NDP\v4' \
        /f >/dev/null 2>&1 || true
    nh_wine reg delete 'HKLM\Software\Wow6432Node\Microsoft\NET Framework Setup\NDP\v4' \
        /f >/dev/null 2>&1 || true
    for path in \
        "$PFX/drive_c/windows/Microsoft.NET"/Framework*/v4.0.30319/diasymreader.dll \
        "$PFX/drive_c/windows/Microsoft.NET"/Framework*/v4.0.30319/fusion.dll \
        "$PFX/drive_c/windows/Microsoft.NET"/Framework*/v4.0.30319/ngen.exe \
        "$PFX/drive_c/windows/system32/dxva2.dll" \
        "$PFX/drive_c/windows/syswow64/dxva2.dll" \
        "$PFX/drive_c/windows/system32/evr.dll" \
        "$PFX/drive_c/windows/syswow64/evr.dll" \
        "$PFX/drive_c/windows/system32/uiautomationcore.dll" \
        "$PFX/drive_c/windows/syswow64/uiautomationcore.dll"; do
        [[ -L $path ]] || continue
        if [[ -e $path ]]; then
            cp -Lf "$path" "$path.alyss-new" &&
                chmod u+w "$path.alyss-new" &&
                mv -f "$path.alyss-new" "$path"
        else
            rm -f "$path"
        fi
    done
}

# Older winetricks writes OnlyUseLatestCLR to the wrong key for 32-bit
# programs. Without the correct key, the next Proton prefix update waits on a
# hidden .NET dialog.
dotnet_registry_fix() {
    nh_wine reg add 'HKLM\Software\Microsoft\.NETFramework' \
        /v OnlyUseLatestCLR /t REG_DWORD /d 1 /f >/dev/null 2>&1 || true
    nh_wine reg add 'HKLM\Software\Wow6432Node\Microsoft\.NETFramework' \
        /v OnlyUseLatestCLR /t REG_DWORD /d 1 /f >/dev/null 2>&1 || true
}

install_dotnet() {
    local protontricks winetricks proton_name
    if dotnet_installed; then
        dotnet_registry_fix
        ok ".NET Framework is in the prefix"
        return 0
    fi
    protontricks=$(command -v protontricks || true)
    [[ -n $protontricks ]] || protontricks=/usr/sbin/protontricks
    winetricks=$(command -v winetricks || true)
    [[ -n $winetricks ]] || winetricks=/usr/sbin/winetricks
    if [[ ! -x $protontricks || ! -x $winetricks ]]; then
        fail "protontricks is not installed. .NET Framework cannot be installed in the prefix."
    fi
    # Protontricks uses the internal name of the Proton tool.
    proton_name=$(proton_compat_name)
    prepare_dotnet_prefix
    note "Installing .NET Framework 4.8 in the prefix (needed by Content Manager). This takes a few minutes."
    if ! PROTON_VERSION="$proton_name" \
        "$protontricks" --no-bwrap -c "$winetricks -q dotnet48" "$APPID"; then
        fail "Could not install .NET Framework 4.8 in the prefix."
    fi
    # Winetricks leaves the prefix on Windows 7. Assetto Corsa uses Windows 10.
    nh_wine winecfg -v win10 >/dev/null 2>&1 || true
    if ! nh_wine cmd /c ver 2>/dev/null | grep -q '10\.0'; then
        nh_wine winecfg -v win10 >/dev/null 2>&1 || true
    fi
    dotnet_registry_fix
    if dotnet_installed; then
        ok ".NET Framework is installed in the prefix"
    else
        fail ".NET Framework is missing from the prefix after installation."
    fi
}

# Check that a ZIP file is valid and has the named file. A partial download or
# a server error page is not a ZIP file.
zip_ok() {
    python3 - "$1" "$2" <<'PY'
import sys, zipfile
try:
    import codecs
    codecs.lookup("cp437")
    enc = None
except LookupError:
    enc = "latin_1"
try:
    with zipfile.ZipFile(sys.argv[1], metadata_encoding=enc) as z:
        names = [
            n.replace("\\", "/").rstrip("/").split("/")[-1].lower()
            for n in z.namelist()
        ]
except Exception:
    sys.exit(1)
sys.exit(0 if sys.argv[2].lower() in names else 1)
PY
}

install_cm() {
    local exe="$GAME/AssettoCorsa.exe"
    local bak="$GAME/AssettoCorsa.exe.Bak"
    local new="$GAME/AssettoCorsa.exe.alyss-new"
    local zip="$CACHE/Content.Manager.zip" url

    if [[ -f $exe ]] && grep -qa 'Content Manager' "$exe" 2>/dev/null; then
        ok "Content Manager is already installed as AssettoCorsa.exe"
        return 0
    fi
    mkdir -p "$CACHE"
    url=$(curl -fsSL --max-time 30 \
        "https://api.github.com/repos/gro-ove/actools/releases/latest" 2>/dev/null |
        python3 -c 'import sys, json
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for a in d.get("assets", []):
    if a.get("name", "").lower().endswith(".zip"):
        print(a.get("browser_download_url", ""))
        break' 2>/dev/null)
    [[ -n $url ]] || url="https://acstuff.club/app/latest.zip"
    local attempt
    for attempt in 1 2; do
        download "$url" "$zip" || fail "Could not download Content Manager."
        zip_ok "$zip" "content manager.exe" && break
        rm -f "$zip"
        if [[ $attempt == 2 ]]; then
            fail "The Content Manager download is not a valid ZIP file."
        fi
        note "The Content Manager download was damaged. Downloading it again."
    done
    if ! python3 - "$zip" "$new" <<'PY'
import sys, zipfile
try:
    import codecs
    codecs.lookup("cp437")
    enc = None
except LookupError:
    enc = "latin_1"
z = zipfile.ZipFile(sys.argv[1], metadata_encoding=enc)
for n in z.namelist():
    if n.replace("\\", "/").rstrip("/").split("/")[-1].lower() == "content manager.exe":
        open(sys.argv[2], "wb").write(z.read(n))
        sys.exit(0)
sys.exit(1)
PY
    then
        rm -f "$new"
        fail "Content Manager was not found in the download."
    fi
    if [[ -f $exe && ! -f $bak && ! -f "$GAME/AssettoCorsa.exe.bak" ]]; then
        mv -f "$exe" "$bak"
        note "The original AssettoCorsa.exe is saved as AssettoCorsa.exe.Bak"
    fi
    mv -f "$new" "$exe"
    if grep -qa 'Content Manager' "$exe" 2>/dev/null; then
        rm -f "$zip"
        ok "Content Manager is installed as AssettoCorsa.exe"
    else
        fail "Content Manager is not valid after installation."
    fi
}

# Install Custom Shaders Patch 0.3.1: dwrite.dll and the extension folder go
# next to acs.exe. Existing files are replaced; extra files are left alone.
install_csp() {
    local zip="$CACHE/lights-patch-v0.3.1.zip"
    local attempt
    for attempt in 1 2; do
        download "https://acstuff.club/patch/?get=0.3.1" "$zip" ||
            fail "Could not download Custom Shaders Patch 0.3.1."
        zip_ok "$zip" "dwrite.dll" && break
        rm -f "$zip"
        if [[ $attempt == 2 ]]; then
            fail "The Custom Shaders Patch 0.3.1 download is not a valid ZIP file."
        fi
        note "The Custom Shaders Patch download was damaged. Downloading it again."
    done
    if ! python3 - "$zip" "$GAME" <<'PY'
import os, shutil, sys, zipfile
zpath, game = sys.argv[1], sys.argv[2]
try:
    import codecs
    codecs.lookup("cp437")
    enc = None
except LookupError:
    enc = "latin_1"
with zipfile.ZipFile(zpath, metadata_encoding=enc) as z:
    names = z.namelist()
    if "dwrite.dll" not in names:
        sys.exit(1)
    for info in z.infolist():
        name = info.filename.replace("\\", "/")
        parts = [p for p in name.split("/") if p not in ("", ".")]
        if not parts or ".." in parts:
            continue
        if parts[0] != "extension" and name != "dwrite.dll":
            continue
        target = os.path.join(game, *parts)
        if info.is_dir():
            os.makedirs(target, exist_ok=True)
            continue
        os.makedirs(os.path.dirname(target), exist_ok=True)
        tmp = target + ".alyss-new"
        with z.open(info) as src, open(tmp, "wb") as dst:
            shutil.copyfileobj(src, dst)
        os.replace(tmp, target)
PY
    then
        fail "Custom Shaders Patch 0.3.1 could not be installed."
    fi
    rm -f "$zip"
    if [[ -f "$GAME/dwrite.dll" && -d "$GAME/extension" ]]; then
        ok "Custom Shaders Patch 0.3.1 is installed"
    else
        fail "Custom Shaders Patch 0.3.1 files are missing after installation."
    fi
}

# Set the Proton version and the Steam start options for Assetto Corsa.
# With keep_nohesi=1 the start options stay on nohesi-launcher when they
# already use it.
# Steam rewrites config.vdf when it exits, so the settings are written when
# Steam is closed. If Steam is running, ask it to shut down and wait for it.
close_steam() {
    local tries=0
    pgrep -u "$UID" -x steam >/dev/null 2>&1 || return 0
    note "Steam is running. Closing Steam to apply the Steam settings."
    timeout 15 steam -shutdown >/dev/null 2>&1 || true
    sleep 1
    while pgrep -u "$UID" -x steam >/dev/null 2>&1; do
        if (( tries >= 60 )); then
            warn "Steam is still running. Close Steam and run this command again to apply the Steam settings."
            return 1
        fi
        tries=$((tries + 1))
        sleep 1
    done
    ok "Steam is closed"
    return 0
}

latest_localconfig() {
    find "$STEAM/userdata" -mindepth 3 -maxdepth 3 -path '*/config/localconfig.vdf' \
        -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -1 | cut -d' ' -f2- || true
}

get_steam_launch_options() {
    local lc
    lc=$(latest_localconfig)
    [[ -n $lc ]] || return 1
    python3 "$NO_HESI_DIR/vdf_set.py" get-launch-options "$lc" "$APPID" 2>/dev/null || true
}

apply_steam_settings() {
    local launch=$1 keep_nohesi=${2:-0}
    local cfg="$STEAM/config/config.vdf" lc="" out rc=0 tool_name
    tool_name=$(proton_compat_name)

    close_steam || return 1
    lc=$(latest_localconfig)
    if [[ -f $cfg ]]; then
        if out=$(python3 "$NO_HESI_DIR/vdf_set.py" set-compat-tool "$cfg" "$APPID" "$tool_name" 2>&1); then
            ok "Steam: Assetto Corsa uses $tool_name ($out)"
        else
            warn "Steam: the Proton version was not set ($out)"
            rc=1
        fi
    else
        warn "Steam: $cfg was not found"
        rc=1
    fi
    if [[ -n $lc ]]; then
        if [[ $keep_nohesi == 1 ]]; then
            out=$(python3 "$NO_HESI_DIR/vdf_set.py" get-launch-options "$lc" "$APPID" 2>/dev/null || true)
            if [[ $out == *nohesi-launcher* ]]; then
                ok "Steam: Assetto Corsa still starts through No Hesi Launcher"
                return "$rc"
            fi
        fi
        if out=$(python3 "$NO_HESI_DIR/vdf_set.py" set-launch-options "$lc" "$APPID" "$launch" 2>&1); then
            ok "Steam: Assetto Corsa start options are set ($out)"
        else
            warn "Steam: the start options were not set ($out)"
            rc=1
        fi
    else
        warn "Steam: localconfig.vdf was not found in $STEAM/userdata"
        rc=1
    fi
    return "$rc"
}

cleanup_downloads() {
    rm -rf "$CACHE"
}
