#!/bin/bash
# Installs nohesi-linux for the current user.
#
#   ./install.sh              copy into ~/.local (or PREFIX)
#   ./install.sh --content-manager-only
#                             install only Content Manager, no No Hesi Launcher
#   ./install.sh --no-hesi-only
#                             install only No Hesi Launcher, no Content Manager
#   ./install.sh --link       link to this folder instead of copying (for development)
#   ./install.sh --desktop    also put the shortcuts on the desktop
#   ./install.sh --uninstall  remove what an install added
#
# Files: PREFIX/share/nohesi-linux/ (scripts and wv2shim.exe), the commands in
# PREFIX/bin, menu entries in PREFIX/share/applications and icons in
# PREFIX/share/icons/hicolor.
set -eu

SRC=$(dirname "$(readlink -f "$0")")
PREFIX=${PREFIX:-$HOME/.local}
LIBDIR=$PREFIX/share/nohesi-linux
BINDIR=$PREFIX/bin
APPDIR=$PREFIX/share/applications
ICONDIR=$PREFIX/share/icons/hicolor
DESKDIR=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")

link=0 desktop=0 uninstall=0 cm_only=0 nohesi_only=0
for arg; do
    case $arg in
        --link) link=1 ;;
        --desktop) desktop=1 ;;
        --uninstall) uninstall=1 ;;
        --content-manager-only) cm_only=1 ;;
        --no-hesi-only) nohesi_only=1 ;;
        -h|--help) sed -n '2,/^set /{/^#/s/^# \{0,1\}//p}' "$0"; exit 0 ;;
        *) echo "Unknown option: $arg (see --help)" >&2; exit 2 ;;
    esac
done

if [ $cm_only = 1 ]; then
    COMMANDS="ac-content-manager"
    DESKTOP_COMMANDS="ac-content-manager"
    FILES="$COMMANDS common.sh nohesi-repair nh_repair.py"
elif [ $nohesi_only = 1 ]; then
    COMMANDS="nohesi-launcher"
    DESKTOP_COMMANDS="nohesi-launcher"
    FILES="$COMMANDS common.sh wv2shim.exe nohesi-repair nh_repair.py"
else
    COMMANDS="nohesi-launcher ac-content-manager"
    # Content Manager is optional for No Hesi. Put only the No Hesi Launcher on
    # the desktop when No Hesi is installed without it.
    DESKTOP_COMMANDS="nohesi-launcher"
    FILES="$COMMANDS common.sh wv2shim.exe nohesi-repair nh_repair.py"
fi

if [ $uninstall = 1 ]; then
    for c in $COMMANDS; do
        if [ -L "$BINDIR/$c" ]; then
            rm -v "$BINDIR/$c"
        elif [ -e "$BINDIR/$c" ]; then
            echo "Not a link, left in place: $BINDIR/$c" >&2
        fi
        rm -fv "$APPDIR/$c.desktop" "$DESKDIR/$c.desktop"
        rm -fv "$ICONDIR"/*/apps/"$c".png
    done
    if [ $cm_only = 0 ]; then
        rm -fv "$DESKDIR/nohesi-launcher.desktop"
    fi
    rm -fv "$BINDIR/nohesi-repair"
    rm -rfv "$LIBDIR"
    exit 0
fi

case $BINDIR in
    *[\"\`\$\\]*) echo "PREFIX must not contain \" \` \$ or \\: $PREFIX" >&2; exit 1 ;;
esac

if [ $cm_only = 0 ] && [ ! -f "$SRC/wv2shim.exe" ]; then
    echo "wv2shim.exe is missing. Build it with 'make' (needs mingw-w64-gcc)," >&2
    echo "or install from a release tarball, which includes it." >&2
    exit 1
fi

# Commands
if [ $link = 1 ]; then
    rm -rf "$LIBDIR"
    target=$SRC
else
    mkdir -p "$LIBDIR"
    for f in $FILES; do
        case $f in
            common.sh|nh_repair.py) mode=644 ;;
            *) mode=755 ;;
        esac
        install -m "$mode" "$SRC/$f" "$LIBDIR/$f"
    done
    # Optional fixes used by nohesi-repair at every start.
    for f in wintrust.dll d3dcompiler_47.dll; do
        [ -f "$SRC/$f" ] && install -m 644 "$SRC/$f" "$LIBDIR/$f"
    done
    target=$LIBDIR
fi
mkdir -p "$BINDIR"
for c in $COMMANDS; do
    ln -sfn "$target/$c" "$BINDIR/$c"
done
if [ $cm_only = 0 ]; then
    ln -sfn "$target/nohesi-repair" "$BINDIR/nohesi-repair"
fi

# Custom Shaders Patch compiles its shaders with d3dcompiler_47.dll. Wine's
# built-in compiler fails on some of them (clouds.fx, pp_gamma.fx and the Lua
# UI shaders): with Linear Color Space the picture is very dark and Lua UIs such
# as No Hesi's do not show. The WebView2 runtime that No Hesi Launcher installs
# brings Microsoft's d3dcompiler_47.dll; copy that one into the prefix's
# system32. common.sh sets d3dcompiler_47=n,b, so Wine uses it when present and
# falls back to its own otherwise. Run this again after a prefix reset or a
# Proton update.
d3dcompiler_status=$(
    # shellcheck source=/dev/null
    . "$SRC/common.sh"
    find_game 2>/dev/null || exit 0
    src=$(find "$PFX/drive_c/Program Files (x86)/Microsoft/EdgeWebView" \
        "$PFX/drive_c/Program Files (x86)/Microsoft/EdgeCore" \
        -iname d3dcompiler_47.dll -size +1M -type f 2>/dev/null | sort -V | tail -1)
    if [ -f "$SRC/d3dcompiler_47.dll" ] &&
        [ "$(stat -c %s "$SRC/d3dcompiler_47.dll" 2>/dev/null || echo 0)" -gt 1000000 ]; then
        src="$SRC/d3dcompiler_47.dll"
    fi
    [ -n "$src" ] || { echo none; exit 0; }
    dst="$PFX/drive_c/windows/system32/d3dcompiler_47.dll"
    if [ -f "$dst" ] && [ ! -L "$dst" ] && cmp -s "$src" "$dst"; then echo ok; exit 0; fi
    mkdir -p "$(dirname "$dst")"
    if cp -f "$src" "$dst.nh-new" && mv -f "$dst.nh-new" "$dst"; then echo installed; rm -f "$dst.nh-new"; else echo failed; rm -f "$dst.nh-new"; fi
) || d3dcompiler_status=failed
case $d3dcompiler_status in
    ok|installed|'') ;;
    none)
        echo "warning: Microsoft d3dcompiler_47.dll not found in the prefix (WebView2 runtime)." >&2
        echo "  Install the WebView2 runtime (README, step 1), then run install.sh again." >&2 ;;
    *)
        echo "warning: could not install d3dcompiler_47.dll into the prefix." >&2 ;;
esac

# Icons. No Hesi's is the one Proton extracted when the launcher's installer
# made its shortcut; it is only there once the launcher is installed in the
# prefix. Content Manager's is content-manager.png, if this folder has one.
if [ -f "$SRC/content-manager.png" ]; then
    install -Dm 644 "$SRC/content-manager.png" "$ICONDIR/256x256/apps/ac-content-manager.png"
fi
if [ $cm_only = 0 ]; then
    nohesi_icon=$(
        # shellcheck source=/dev/null
        . "$SRC/common.sh"
        find_game 2>/dev/null
        find "$PFX/drive_c/proton_shortcuts/icons" -path '*/apps/*_NoHesiLauncher.0.png' 2>/dev/null |
            sort -V | tail -1   # the largest size
    ) || true
    if [ -n "$nohesi_icon" ]; then
        size=$(basename "$(dirname "$(dirname "$nohesi_icon")")")
        install -Dm 644 "$nohesi_icon" "$ICONDIR/$size/apps/nohesi-launcher.png"
    else
        echo "No Hesi Launcher icon not found in the prefix; run this again after installing the launcher." >&2
    fi
fi
# Refresh the icon cache so new icons show up without logging out.
if command -v gtk-update-icon-cache >/dev/null 2>&1 && [ -d "$ICONDIR" ]; then
    gtk-update-icon-cache -f -t "$ICONDIR" >/dev/null 2>&1 || true
fi

# Menu entries, with the full path in Exec because ~/.local/bin is not always
# in the PATH of the desktop session, and a generic icon if there is no own one.
mkdir -p "$APPDIR"
for c in $COMMANDS; do
    icon=$c
    compgen -G "$ICONDIR/*/apps/$c.png" >/dev/null || icon=applications-games
    sed -e "s|^Exec=.*|Exec=\"$BINDIR/$c\"|" -e "s|^Icon=.*|Icon=$icon|" \
        "$SRC/$c.desktop" > "$APPDIR/$c.desktop"
    chmod 644 "$APPDIR/$c.desktop"
    if [ $desktop = 1 ]; then
        case " $DESKTOP_COMMANDS " in
            *" $c "*)
                mkdir -p "$DESKDIR"
                install -m 755 "$APPDIR/$c.desktop" "$DESKDIR/$c.desktop"
                # GNOME only starts desktop launchers that are marked as trusted.
                gio set "$DESKDIR/$c.desktop" metadata::trusted true 2>/dev/null || true
                ;;
        esac
    fi
done
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPDIR" >/dev/null 2>&1 || true
fi

installed=""
for c in $COMMANDS; do
    installed="${installed:+$installed, }$BINDIR/$c"
done
if [ $cm_only = 0 ]; then
    installed="$installed, $BINDIR/nohesi-repair"
fi
echo "Installed: $installed"
case ":$PATH:" in
    *":$BINDIR:"*) ;;
    *) echo "Note: $BINDIR is not in PATH. The menu entries work without it." ;;
esac
