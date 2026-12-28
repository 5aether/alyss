#!/usr/bin/env bash
# Install Deadband for supported controllers and mice and add its udev rules.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

DEADBAND_API="https://api.github.com/repos/broroeror/deadband/releases/latest"
DEADBAND_FALLBACK="https://github.com/broroeror/deadband/releases/download/v0.9.1/Deadband-0.9.1-x86_64.AppImage"
DEADBAND_RAW="https://raw.githubusercontent.com/broroeror/deadband/main"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/alyss-deadband"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

banner "Alyss Deadband setup" "Install Deadband for supported controllers and mice and add its device access rules."
note "You will be asked for the admin password once."

step "Download"

mkdir -p "$CACHE" "$DATA/deadband" "$HOME/.local/bin" \
    "$DATA/applications" "$DATA/icons/hicolor/256x256/apps"

url=$(curl -fsSL --max-time 30 "$DEADBAND_API" 2>/dev/null |
    python3 -c 'import sys, json
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(0)
for a in d.get("assets", []):
    if a.get("name", "").endswith("-x86_64.AppImage"):
        print(a.get("browser_download_url", ""))
        break' 2>/dev/null)
[[ -n $url ]] || url=$DEADBAND_FALLBACK

note "Downloading Deadband (about 210 MB)"
if [[ ! -s "$CACHE/Deadband.AppImage" ]]; then
    curl -fL --retry 3 -C - -o "$CACHE/Deadband.AppImage" "$url" ||
        fail "Could not download Deadband."
fi
if [[ $(head -c 4 "$CACHE/Deadband.AppImage" | od -An -tx1 | tr -d ' \n') != "7f454c46" ]]; then
    rm -f "$CACHE/Deadband.AppImage"
    fail "The Deadband download is not a valid AppImage file."
fi

step "Install Deadband"
install -m 0755 "$CACHE/Deadband.AppImage" "$DATA/deadband/Deadband.AppImage" ||
    fail "Could not install Deadband."
ok "Deadband is installed in $DATA/deadband"

cat > "$HOME/.local/bin/deadband" <<EOF
#!/usr/bin/env bash
exec "$DATA/deadband/Deadband.AppImage" "\$@"
EOF
chmod 0755 "$HOME/.local/bin/deadband"

cat > "$DATA/applications/deadband.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Deadband
Comment=Configure supported controllers and mice
Exec="$HOME/.local/bin/deadband"
Icon=deadband
Terminal=false
Categories=Settings;HardwareSettings;
Keywords=controller;gamepad;mouse;deadzone;
EOF
chmod 0644 "$DATA/applications/deadband.desktop"

if curl -fsSL --max-time 60 -o "$TMP/icon.png" "$DEADBAND_RAW/assets/icon.png" &&
    [[ -s "$TMP/icon.png" ]]; then
    install -m 0644 "$TMP/icon.png" "$DATA/icons/hicolor/256x256/apps/deadband.png"
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$DATA/applications" >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t "$DATA/icons/hicolor" >/dev/null 2>&1 || true
fi
ok "The deadband command and menu entry are installed"

step "Device access rules"
rules=(
    "70-gamesir.rules"
    "packaging/udev/70-deadband-g502x.rules"
    "packaging/udev/70-deadband-glorious.rules"
    "packaging/udev/70-deadband-razer.rules"
)
rule_paths=()
for rule in "${rules[@]}"; do
    name=$(basename "$rule")
    if curl -fsSL --max-time 60 -o "$TMP/$name" "$DEADBAND_RAW/$rule" &&
        [[ -s "$TMP/$name" ]]; then
        rule_paths+=("$TMP/$name")
    else
        warn "Could not download the rule file: $rule"
    fi
done

status=0
if (( ${#rule_paths[@]} > 0 )); then
    if pkexec /usr/bin/env ALYSS_COLOR="$A_COLOR" ALYSS_ACCENT="$A_RGB" \
        /usr/libexec/alyss/deadband-apply-root.sh "${rule_paths[@]}"; then
        ok "The device access rules are installed"
    else
        warn "The device access rules were not installed. Run this command again to try them."
        status=1
    fi
else
    warn "No device access rules were downloaded. Deadband is installed without them."
    status=1
fi

rm -rf "$CACHE"
printf '\n%s✓ Deadband is ready.%s Start it from the app menu or with: deadband\n' "$A_GREEN" "$A_RESET"
note "Unplug and reconnect your controller or mouse once before you use it."
exit "$status"
