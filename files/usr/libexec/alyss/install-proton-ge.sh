#!/usr/bin/env bash
# Install the latest GE-Proton release from GitHub into Steam.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/alyss-proton-ge"

banner "Alyss GE-Proton installer" "Install the latest GE-Proton release from GitHub into Steam."

step "Checks"

# Find the native Steam client folder.
for d in "$HOME/.steam/root" "$HOME/.steam/steam" "$HOME/.local/share/Steam"; do
    if [[ -d $d/steamapps ]]; then
        STEAM=$(readlink -f "$d")
        break
    fi
done
[[ -n ${STEAM:-} ]] || fail "Steam was not found. Start Steam once and run this command again."
ok "Steam: $STEAM"

# Ask GitHub for the latest GE-Proton tag.
url=$(curl -fsSL --max-time 30 -o /dev/null -w '%{url_effective}' \
    "https://github.com/GloriousEggroll/proton-ge-custom/releases/latest" 2>/dev/null || true)
TAG="${url##*/}"
if [[ -z $TAG || $TAG == latest || ! $TAG =~ ^GE-Proton[0-9A-Za-z._-]+$ ]]; then
    fail "Could not find the latest GE-Proton release. Check the network connection."
fi
ok "Latest release: $TAG"

DEST="$STEAM/compatibilitytools.d"
TOOL="$DEST/$TAG"
if [[ -x $TOOL/proton ]]; then
    ok "$TAG is already installed: $TOOL"
    exit 0
fi

step "Install $TAG"

mkdir -p "$CACHE" "$DEST"
tgz="$CACHE/$TAG-x86_64.tar.gz"
if [[ ! -s $tgz ]]; then
    note "Downloading $TAG from GitHub (about 600 MB)"
    curl -fL --retry 3 -C - -o "$tgz" \
        "https://github.com/GloriousEggroll/proton-ge-custom/releases/download/$TAG/$TAG-x86_64.tar.gz" ||
        fail "Could not download $TAG."
fi

note "Extracting $TAG into $DEST. This takes a few minutes."
if ! tar -xzf "$tgz" -C "$DEST"; then
    fail "Could not extract $TAG."
fi
if [[ ! -x $TOOL/proton ]]; then
    other=$(find "$DEST" -mindepth 1 -maxdepth 1 -type d \
        -name "$TAG*" ! -path "$TOOL" 2>/dev/null | head -1)
    if [[ -n $other && -x $other/proton ]]; then
        mv "$other" "$TOOL"
    fi
fi
rm -f "$tgz"
[[ -x $TOOL/proton ]] || fail "$TAG was not installed correctly."
ok "$TAG is installed: $TOOL"
note "Restart Steam and select $TAG for Assetto Corsa in Properties > Compatibility."
