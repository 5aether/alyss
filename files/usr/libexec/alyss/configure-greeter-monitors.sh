#!/usr/bin/env bash
# Configure the Niri monitors of the Mandara greeter.
# It reads the current Niri outputs, lets the user choose every output setting
# with the Alyss terminal UI, and writes /etc/skel/.config/niri/greeter.kdl.
set -uo pipefail

# shellcheck source=/dev/null
. /usr/libexec/alyss/ui.sh

GREETER_KDL="${ALYSS_GREETER_KDL:-/etc/skel/.config/niri/greeter.kdl}"

# Live Niri data for the connected outputs.
declare -a LIVE_ORDER=()
declare -A O_LIVE=() O_MAKE=() O_MODEL=() O_SERIAL=()
declare -A O_VRR_SUP=() O_CURRENT_MODE=() O_CURRENT_CUSTOM=()
declare -A O_CUR_SCALE=() O_CUR_TRANSFORM=() O_CUR_X=() O_CUR_Y=()
declare -A O_VRR_ENABLED=() O_MODES=()
FOCUSED_NAME=""
LIVE_JSON=""

# Settings of the greeter output blocks.
declare -a OUTPUTS=()
declare -A O_ENABLED=() O_MODE=() O_MODE_CUSTOM=() O_MODELINE=()
declare -A O_SCALE=() O_TRANSFORM=() O_POS_X=() O_POS_Y=()
declare -A O_FOCUS=() O_VRR=() O_BACKDROP=()

make_temp() {
    mktemp --suffix=.kdl
}

kdl_esc() {
    local s=$1
    s=${s//\\/\\\\}
    s=${s//\"/\\\"}
    printf '%s' "$s"
}

onoff() {
    if [[ ${1:-0} == 1 ]]; then printf 'on'; else printf 'off'; fi
}

is_in_outputs() {
    local needle=$1 item
    for item in "${OUTPUTS[@]}"; do
        [[ ${item,,} == ${needle,,} ]] && return 0
    done
    return 1
}

menu_choice() {
    local key=$1 label=$2 iscur=${3:-0}
    printf '  %s%s%s. %s' "$A_ACCENT" "$key" "$A_RESET" "$label"
    if [[ $iscur == 1 ]]; then
        printf '  %s✓%s' "$A_GREEN" "$A_RESET"
    fi
    printf '\n'
}

ask_choice() {
    local prompt=$1
    printf '\n  %s%s%s ' "$A_BOLD" "$prompt" "$A_RESET"
    if ! IFS= read -r CHOICE; then
        printf '\n'
        return 1
    fi
    CHOICE=${CHOICE//$'\r'/}
    CHOICE=${CHOICE#"${CHOICE%%[![:space:]]*}"}
    CHOICE=${CHOICE%"${CHOICE##*[![:space:]]}"}
    return 0
}

mode_desc() {
    local name=$1 m
    m=${O_MODE["$name"]:-}
    if [[ -z $m ]]; then
        printf 'auto'
    elif [[ ${O_MODE_CUSTOM["$name"]:-0} == 1 ]]; then
        printf 'custom %s' "$m"
    else
        printf '%s' "$m"
    fi
}

scale_desc() {
    local name=$1
    printf '%s' "${O_SCALE["$name"]:-auto}"
}

transform_desc() {
    local name=$1
    printf '%s' "${O_TRANSFORM["$name"]:-normal}"
}

position_desc() {
    local name=$1 x y
    x=${O_POS_X["$name"]:-}
    y=${O_POS_Y["$name"]:-}
    if [[ -n $x && -n $y ]]; then
        printf 'x=%s y=%s' "$x" "$y"
    else
        printf 'auto'
    fi
}

vrr_short() {
    local name=$1
    case ${O_VRR["$name"]:-} in
        always) printf 'on' ;;
        on-demand) printf 'on-demand' ;;
        *) printf 'off' ;;
    esac
}

vrr_desc() {
    local name=$1
    case ${O_VRR["$name"]:-} in
        always) printf 'always on' ;;
        on-demand) printf 'on demand (only for VRR windows)' ;;
        *) printf 'off' ;;
    esac
}

backdrop_desc() {
    local name=$1
    printf '%s' "${O_BACKDROP["$name"]:-auto}"
}

modeline_desc() {
    local name=$1
    if [[ -n ${O_MODELINE["$name"]:-} ]]; then
        printf 'custom'
    else
        printf 'none'
    fi
}

normalize_mode() {
    local raw=$1 w h rate frac out
    local re='^([0-9]+)x([0-9]+)(@([0-9]+)(\.([0-9]{1,3}))?)?$'
    [[ $raw =~ $re ]] || return 1
    w=${BASH_REMATCH[1]}
    h=${BASH_REMATCH[2]}
    rate=${BASH_REMATCH[4]:-}
    frac=${BASH_REMATCH[6]:-0}
    if ! awk -v w="$w" -v h="$h" -v r="${rate:-1}" \
        'BEGIN { exit !(w > 0 && h > 0 && r > 0) }'; then
        return 1
    fi
    if [[ -n $rate ]]; then
        out=$(printf '%sx%s@%.3f' "$w" "$h" "$rate.$frac")
    else
        out="${w}x${h}"
    fi
    printf '%s' "$out"
}

load_live_outputs() {
    local lines kind a b c d e f g h i j k l

    LIVE_JSON=""
    if command -v niri >/dev/null 2>&1; then
        LIVE_JSON=$(niri msg -j outputs 2>/dev/null) || LIVE_JSON=""
    fi
    [[ $LIVE_JSON == "{}" ]] && LIVE_JSON=""

    lines=$(python3 - "$LIVE_JSON" <<'PY'
import json
import sys

raw = sys.argv[1] if len(sys.argv) > 1 else ""
data = {}
if raw.strip():
    try:
        data = json.loads(raw)
    except Exception:
        data = {}

def fmt_mode(modes, index):
    if isinstance(index, int) and 0 <= index < len(modes):
        m = modes[index]
        return f'{m["width"]}x{m["height"]}@{m["refresh_rate"] / 1000:.3f}'
    return ""

TRANSFORMS = {
    "normal": "normal",
    "rotate90": "90",
    "rotate180": "180",
    "rotate270": "270",
    "90": "90",
    "180": "180",
    "270": "270",
    "flipped": "flipped",
    "flipped90": "flipped-90",
    "flipped-90": "flipped-90",
    "flipped180": "flipped-180",
    "flipped-180": "flipped-180",
    "flipped270": "flipped-270",
    "flipped-270": "flipped-270",
}

for name, info in sorted(data.items()):
    modes = info.get("modes") or []
    cur_idx = info.get("current_mode")
    cur_mode = fmt_mode(modes, cur_idx)
    logical = info.get("logical") or {}
    scale = logical.get("scale", "")
    if isinstance(scale, (int, float)):
        scale = f"{scale:g}"
    transform = str(logical.get("transform", "Normal")).lower()
    transform = TRANSFORMS.get(transform, "normal")
    x = logical.get("x", "")
    y = logical.get("y", "")
    fields = [
        "OUTPUT",
        name,
        str(info.get("make") or ""),
        str(info.get("model") or ""),
        str(info.get("serial") or ""),
        "1" if info.get("vrr_supported") else "0",
        cur_mode,
        "1" if info.get("is_custom_mode") else "0",
        str(scale),
        transform,
        str(x),
        str(y),
        "1" if info.get("vrr_enabled") else "0",
    ]
    print("|".join(f.replace("\n", " ").replace("\r", " ") for f in fields))

    seen = {}
    for idx, m in enumerate(modes):
        mode = f'{m["width"]}x{m["height"]}@{m["refresh_rate"] / 1000:.3f}'
        pref = 1 if m.get("is_preferred") else 0
        cur = 1 if idx == cur_idx else 0
        if mode in seen:
            seen[mode][0] |= pref
            seen[mode][1] |= cur
        else:
            seen[mode] = [pref, cur]
    for mode, flags in seen.items():
        print(f"MODE|{name}|{mode}|{flags[0]}|{flags[1]}")
PY
    ) || lines=""

    while IFS='|' read -r kind a b c d e f g h i j k l; do
        [[ -z $kind ]] && continue
        case $kind in
            OUTPUT)
                LIVE_ORDER+=("$a")
                O_LIVE["$a"]=1
                O_MAKE["$a"]=$b
                O_MODEL["$a"]=$c
                O_SERIAL["$a"]=$d
                O_VRR_SUP["$a"]=$e
                O_CURRENT_MODE["$a"]=$f
                O_CURRENT_CUSTOM["$a"]=$g
                O_CUR_SCALE["$a"]=$h
                O_CUR_TRANSFORM["$a"]=$i
                O_CUR_X["$a"]=$j
                O_CUR_Y["$a"]=$k
                O_VRR_ENABLED["$a"]=$l
                O_MODES["$a"]=""
                ;;
            MODE)
                O_MODES["$a"]+="$b|$c|$d"$'\n'
                ;;
        esac
    done <<< "$lines"

    FOCUSED_NAME=""
    if [[ -n $LIVE_JSON ]] && command -v niri >/dev/null 2>&1; then
        FOCUSED_NAME=$(niri msg -j focused-output 2>/dev/null | python3 -c 'import json, sys
try:
    print(json.load(sys.stdin).get("name", ""))
except Exception:
    pass' 2>/dev/null) || FOCUSED_NAME=""
        FOCUSED_NAME=${FOCUSED_NAME//$'\n'/}
    fi
}

parse_existing_config() {
    [[ -r $GREETER_KDL ]] || return 0
    local lines kind name a b c d

    lines=$(python3 - "$GREETER_KDL" <<'PY'
import sys

path = sys.argv[1]
try:
    text = open(path, encoding="utf-8").read()
except Exception:
    sys.exit(0)

def tokenize(text):
    tokens = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c in " \t\r":
            i += 1
        elif c == "\n" or c == ";":
            tokens.append(("sep", c, c))
            i += 1
        elif c == "/" and i + 1 < n and text[i + 1] == "/":
            j = text.find("\n", i)
            i = n if j == -1 else j
        elif c == "/" and i + 1 < n and text[i + 1] == "*":
            j = text.find("*/", i + 2)
            i = n if j == -1 else j + 2
        elif c in "{}":
            tokens.append(("brace", c, c))
            i += 1
        elif c == '"':
            j = i + 1
            buf = []
            while j < n:
                ch = text[j]
                if ch == "\\" and j + 1 < n:
                    nxt = text[j + 1]
                    if nxt == "n":
                        buf.append("\n")
                    elif nxt == "t":
                        buf.append("\t")
                    else:
                        buf.append(nxt)
                    j += 2
                elif ch == '"':
                    j += 1
                    break
                else:
                    buf.append(ch)
                    j += 1
            tokens.append(("string", "".join(buf), text[i:j]))
            i = j
        else:
            j = i
            while j < n and text[j] not in ' \t\r\n;{}"':
                j += 1
            tokens.append(("word", text[i:j], text[i:j]))
            i = j
    return tokens

def parse_nodes(tokens):
    def block(idx):
        nodes = []
        while idx < len(tokens):
            kind, val, _ = tokens[idx]
            if kind == "sep":
                idx += 1
                continue
            if kind == "brace" and val == "}":
                return nodes, idx + 1
            if kind == "brace" and val == "{":
                idx += 1
                continue
            node = {"name": val, "args": [], "props": {}, "children": []}
            idx += 1
            while idx < len(tokens):
                k2, v2, r2 = tokens[idx]
                if k2 == "sep":
                    idx += 1
                    break
                if k2 == "brace" and v2 == "{":
                    node["children"], idx = block(idx + 1)
                    break
                if k2 == "brace" and v2 == "}":
                    break
                if k2 == "word" and "=" in v2 and not v2.startswith("="):
                    key, _, val = v2.partition("=")
                    node["props"][key] = val
                else:
                    node["args"].append((k2, v2, r2))
                idx += 1
            nodes.append(node)
        return nodes, idx
    return block(0)[0]

def sarg(node, idx=0):
    if len(node["args"]) > idx:
        return node["args"][idx][1]
    return ""

for node in parse_nodes(tokenize(text)):
    if node["name"] != "output" or not node["args"] or node["args"][0][0] != "string":
        continue
    name = node["args"][0][1].replace("\n", " ").replace("|", "/")
    out = [f"OUTPUT|{name}"]
    enabled = True
    for ch in node["children"]:
        n = ch["name"]
        if n == "off":
            enabled = False
        elif n == "mode":
            mode = sarg(ch).replace("\n", " ")
            custom = "1" if ch["props"].get("custom") == "true" else "0"
            if mode:
                out.append(f"MODE|{name}|{mode}|{custom}")
        elif n == "modeline":
            raw = " ".join(r for (_, _, r) in ch["args"])
            if raw:
                out.append(f"MODELINE|{name}|{raw}")
        elif n == "scale":
            val = sarg(ch)
            if val:
                out.append(f"SCALE|{name}|{val}")
        elif n == "transform":
            val = sarg(ch)
            if val:
                out.append(f"TRANSFORM|{name}|{val}")
        elif n == "position":
            x = ch["props"].get("x", "")
            y = ch["props"].get("y", "")
            if x != "":
                out.append(f"POS_X|{name}|{x}")
            if y != "":
                out.append(f"POS_Y|{name}|{y}")
        elif n == "focus-at-startup":
            out.append(f"FOCUS|{name}|1")
        elif n == "variable-refresh-rate":
            vrr = "on-demand" if ch["props"].get("on-demand") == "true" else "always"
            out.append(f"VRR|{name}|{vrr}")
        elif n == "backdrop-color":
            val = sarg(ch)
            if val:
                out.append(f"BACKDROP|{name}|{val}")
    if not enabled:
        out.append(f"ENABLED|{name}|0")
    print("\n".join(out))
PY
    ) || lines=""

    while IFS='|' read -r kind name a b c d; do
        [[ -z $kind ]] && continue
        case $kind in
            OUTPUT)
                if ! is_in_outputs "$name"; then
                    OUTPUTS+=("$name")
                fi
                O_ENABLED["$name"]=1
                O_MODE["$name"]=""
                O_MODE_CUSTOM["$name"]=0
                O_MODELINE["$name"]=""
                O_SCALE["$name"]=""
                O_TRANSFORM["$name"]=""
                O_POS_X["$name"]=""
                O_POS_Y["$name"]=""
                O_FOCUS["$name"]=0
                O_VRR["$name"]=""
                O_BACKDROP["$name"]=""
                ;;
            ENABLED) O_ENABLED["$name"]=$a ;;
            MODE) O_MODE["$name"]=$a; O_MODE_CUSTOM["$name"]=$b ;;
            MODELINE) O_MODELINE["$name"]=$a ;;
            SCALE) O_SCALE["$name"]=$a ;;
            TRANSFORM) O_TRANSFORM["$name"]=$a ;;
            POS_X) O_POS_X["$name"]=$a ;;
            POS_Y) O_POS_Y["$name"]=$a ;;
            FOCUS) O_FOCUS["$name"]=$a ;;
            VRR) O_VRR["$name"]=$a ;;
            BACKDROP) O_BACKDROP["$name"]=$a ;;
        esac
    done <<< "$lines"
}

init_manual_state() {
    local name=$1
    O_LIVE["$name"]=0
    O_ENABLED["$name"]=1
    O_MODE["$name"]=""
    O_MODE_CUSTOM["$name"]=0
    O_MODELINE["$name"]=""
    O_SCALE["$name"]=""
    O_TRANSFORM["$name"]=""
    O_POS_X["$name"]=""
    O_POS_Y["$name"]=""
    O_FOCUS["$name"]=0
    O_VRR["$name"]=""
    O_BACKDROP["$name"]=""
}

seed_live_state() {
    local name=$1 focus=${2:-0}
    O_ENABLED["$name"]=1
    O_MODE["$name"]=${O_CURRENT_MODE["$name"]:-}
    O_MODE_CUSTOM["$name"]=${O_CURRENT_CUSTOM["$name"]:-0}
    O_MODELINE["$name"]=""
    O_SCALE["$name"]=${O_CUR_SCALE["$name"]:-}
    O_TRANSFORM["$name"]=${O_CUR_TRANSFORM["$name"]:-normal}
    O_POS_X["$name"]=${O_CUR_X["$name"]:-}
    O_POS_Y["$name"]=${O_CUR_Y["$name"]:-}
    if [[ ${O_VRR_ENABLED["$name"]:-0} == 1 ]]; then
        O_VRR["$name"]="always"
    else
        O_VRR["$name"]=""
    fi
    O_BACKDROP["$name"]=""
    O_FOCUS["$name"]=$focus
}

seed_all_live() {
    local name focus any=0
    for name in "${LIVE_ORDER[@]}"; do
        is_in_outputs "$name" && continue
        OUTPUTS+=("$name")
        focus=0
        if [[ -n $FOCUSED_NAME && $name == "$FOCUSED_NAME" ]]; then
            focus=1
            any=1
        fi
        seed_live_state "$name" "$focus"
    done
    if (( any == 0 )) && (( ${#OUTPUTS[@]} > 0 )); then
        O_FOCUS["${OUTPUTS[0]}"]=1
    fi
}

fallback_connected_outputs() {
    local p base st name
    for p in /sys/class/drm/card*-*; do
        [[ -e $p/status ]] || continue
        st=$(cat "$p/status" 2>/dev/null || true)
        [[ $st == connected ]] || continue
        base=${p##*/}
        name=${base#*-}
        [[ -n $name ]] || continue
        is_in_outputs "$name" && continue
        OUTPUTS+=("$name")
        init_manual_state "$name"
    done
}

print_monitor_summary() {
    local idx=$1 name=$2 meta parts
    printf '  %s%s%s. %s%s%s' "$A_ACCENT" "$idx" "$A_RESET" "$A_BOLD" "$name" "$A_RESET"
    if [[ ${O_LIVE["$name"]:-0} == 1 ]]; then
        meta="${O_MAKE["$name"]:-} ${O_MODEL["$name"]:-}"
        meta=${meta#" "}
        meta=${meta%" "}
        if [[ -n $meta ]]; then
            printf '  %s%s%s' "$A_DIM" "$meta" "$A_RESET"
        fi
    fi
    printf '\n'
    if [[ ${O_ENABLED["$name"]:-1} == 0 ]]; then
        printf '     %soff%s\n' "$A_DIM" "$A_RESET"
        return
    fi
    parts="mode $(mode_desc "$name") · scale $(scale_desc "$name") · $(transform_desc "$name") · $(position_desc "$name")"
    if [[ ${O_FOCUS["$name"]:-0} == 1 ]]; then
        parts+=" · focus"
    fi
    parts+=" · vrr $(vrr_short "$name")"
    if [[ -n ${O_BACKDROP["$name"]:-} ]]; then
        parts+=" · backdrop ${O_BACKDROP["$name"]}"
    fi
    if [[ -n ${O_MODELINE["$name"]:-} ]]; then
        parts+=" · modeline"
    fi
    printf '     %s%s%s\n' "$A_DIM" "$parts" "$A_RESET"
}

mode_menu() {
    local name=$1 m pref cur label iscur i choice
    local -a modes=() labels=()
    while IFS='|' read -r m pref cur; do
        [[ -z $m ]] && continue
        modes+=("$m")
        label=$m
        if [[ $pref == 1 && $cur == 1 ]]; then
            label+=" (preferred, current session)"
        elif [[ $pref == 1 ]]; then
            label+=" (preferred)"
        elif [[ $cur == 1 ]]; then
            label+=" (current session)"
        fi
        labels+=("$label")
    done <<< "${O_MODES["$name"]:-}"

    while true; do
        printf '\n'
        step "Mode for $name"
        printf '  %sCurrent: %s%s\n\n' "$A_DIM" "$(mode_desc "$name")" "$A_RESET"
        iscur=0
        if [[ -z ${O_MODE["$name"]:-} && ${O_MODE_CUSTOM["$name"]:-0} != 1 ]]; then
            iscur=1
        fi
        menu_choice 1 "Automatic (Niri picks the best mode)" "$iscur"
        for (( i=0; i<${#modes[@]}; i++ )); do
            iscur=0
            if [[ ${O_MODE["$name"]:-} == "${modes[i]}" && ${O_MODE_CUSTOM["$name"]:-0} != 1 ]]; then
                iscur=1
            fi
            menu_choice "$((i + 2))" "${labels[i]}" "$iscur"
        done
        printf '\n'
        menu_choice t "Type a mode (for example 1920x1080 or 2560x1440@120.000)" 0
        menu_choice c "Custom mode with custom=true (advanced)" 0
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose a mode:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            t|T)
                if ! ask_choice "Mode (WxH or WxH@refresh):"; then printf '\n'; return; fi
                if [[ -z $CHOICE ]]; then continue; fi
                if ! m=$(normalize_mode "$CHOICE"); then
                    warn "Use a mode like 2560x1440 or 2560x1440@144.000."
                    continue
                fi
                O_MODE["$name"]=$m
                O_MODE_CUSTOM["$name"]=0
                ;;
            c|C)
                printf '\n'
                warn "Custom modes are not guaranteed to work. Use them at your own risk."
                if ! ask_choice "Custom mode (WxH@refresh, refresh is required):"; then printf '\n'; return; fi
                if [[ -z $CHOICE ]]; then continue; fi
                if ! m=$(normalize_mode "$CHOICE") || [[ $m != *@* ]]; then
                    warn "Use a custom mode like 2560x1440@100.000. The refresh rate is required."
                    continue
                fi
                O_MODE["$name"]=$m
                O_MODE_CUSTOM["$name"]=1
                ;;
            *)
                choice=$CHOICE
                if [[ $choice =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#modes[@]} + 1 )); then
                    if (( choice == 1 )); then
                        O_MODE["$name"]=""
                        O_MODE_CUSTOM["$name"]=0
                    else
                        O_MODE["$name"]=${modes[choice - 2]}
                        O_MODE_CUSTOM["$name"]=0
                    fi
                else
                    warn "Choose a number from the list or t/c."
                fi
                ;;
        esac
    done
}

scale_menu() {
    local name=$1 iscur i val
    local -a presets=("1" "1.25" "1.5" "1.75" "2")
    while true; do
        printf '\n'
        step "Scale for $name"
        printf '  %sCurrent: %s%s\n\n' "$A_DIM" "$(scale_desc "$name")" "$A_RESET"
        iscur=0
        [[ -z ${O_SCALE["$name"]:-} ]] && iscur=1
        menu_choice 1 "Automatic (Niri guesses from the monitor size)" "$iscur"
        for (( i=0; i<${#presets[@]}; i++ )); do
            iscur=0
            [[ ${O_SCALE["$name"]:-} == "${presets[i]}" ]] && iscur=1
            menu_choice "$((i + 2))" "${presets[i]}" "$iscur"
        done
        printf '\n'
        menu_choice c "Custom scale (between 0 and 10)" 0
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose a scale:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            c|C)
                if ! ask_choice "Scale (for example 1.5):"; then printf '\n'; return; fi
                val=$CHOICE
                if [[ -z $val ]]; then continue; fi
                if [[ ! $val =~ ^([0-9]+(\.[0-9]+)?|\.[0-9]+)$ ]] ||
                    ! awk -v s="$val" 'BEGIN { exit !(s > 0 && s <= 10) }'; then
                    warn "Scale must be a number greater than 0 and at most 10."
                    continue
                fi
                O_SCALE["$name"]=$val
                ;;
            *)
                val=$CHOICE
                if [[ $val =~ ^[0-9]+$ ]] && (( val >= 1 && val <= ${#presets[@]} + 1 )); then
                    if (( val == 1 )); then
                        O_SCALE["$name"]=""
                    else
                        O_SCALE["$name"]=${presets[val - 2]}
                    fi
                else
                    warn "Choose a number from the list or c."
                fi
                ;;
        esac
    done
}

transform_menu() {
    local name=$1 cur i iscur
    local -a values=(normal 90 180 270 flipped flipped-90 flipped-180 flipped-270)
    local -a labels=("Normal" "90 degrees counterclockwise" "180 degrees" "270 degrees counterclockwise" "Flipped" "Flipped, 90 degrees" "Flipped, 180 degrees" "Flipped, 270 degrees")
    while true; do
        cur=${O_TRANSFORM["$name"]:-normal}
        printf '\n'
        step "Rotation and flip for $name"
        printf '  %sCurrent: %s%s\n\n' "$A_DIM" "$cur" "$A_RESET"
        for (( i=0; i<${#values[@]}; i++ )); do
            iscur=0
            [[ $cur == "${values[i]}" ]] && iscur=1
            menu_choice "$((i + 1))" "${labels[i]}" "$iscur"
        done
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose a rotation:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            *)
                if [[ $CHOICE =~ ^[0-9]+$ ]] && (( CHOICE >= 1 && CHOICE <= ${#values[@]} )); then
                    O_TRANSFORM["$name"]=${values[CHOICE - 1]}
                else
                    warn "Choose a number from the list."
                fi
                ;;
        esac
    done
}

position_menu() {
    local name=$1 x y iscur
    while true; do
        printf '\n'
        step "Position for $name"
        printf '  %sCurrent: %s%s\n' "$A_DIM" "$(position_desc "$name")" "$A_RESET"
        note "Positions use logical pixels, after scale and rotation."
        printf '\n'
        iscur=0
        if [[ -z ${O_POS_X["$name"]:-} || -z ${O_POS_Y["$name"]:-} ]]; then
            iscur=1
        fi
        menu_choice 1 "Automatic (Niri places the monitor)" "$iscur"
        menu_choice 2 "Custom position (x and y)" 0
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose a position:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            1)
                O_POS_X["$name"]=""
                O_POS_Y["$name"]=""
                ;;
            2)
                printf '\n'
                while true; do
                    if ! ask_choice "X position in logical pixels (for example 0):"; then printf '\n'; return; fi
                    x=$CHOICE
                    if [[ $x =~ ^-?[0-9]+$ ]]; then break; fi
                    warn "Type a whole number for X, for example 0 or 2560."
                done
                while true; do
                    if ! ask_choice "Y position in logical pixels (for example 0):"; then printf '\n'; return; fi
                    y=$CHOICE
                    if [[ $y =~ ^-?[0-9]+$ ]]; then break; fi
                    warn "Type a whole number for Y, for example 0 or 20."
                done
                O_POS_X["$name"]=$x
                O_POS_Y["$name"]=$y
                ;;
            *) warn "Choose 1, 2 or 0." ;;
        esac
    done
}

vrr_menu() {
    local name=$1 cur iscur
    while true; do
        printf '\n'
        step "Variable refresh rate for $name"
        if [[ ${O_LIVE["$name"]:-0} == 1 ]]; then
            if [[ ${O_VRR_SUP["$name"]:-0} == 1 ]]; then
                note "Niri reports that this monitor supports variable refresh rate."
            else
                warn "Niri reports that this monitor does not support variable refresh rate."
            fi
        else
            note "Connect the monitor in Niri to check variable refresh rate support."
        fi
        cur=${O_VRR["$name"]:-}
        printf '\n  %sCurrent: %s%s\n\n' "$A_DIM" "$(vrr_desc "$name")" "$A_RESET"
        iscur=0
        [[ -z $cur ]] && iscur=1
        menu_choice 1 "Off" "$iscur"
        iscur=0
        [[ $cur == always ]] && iscur=1
        menu_choice 2 "Always on" "$iscur"
        iscur=0
        [[ $cur == on-demand ]] && iscur=1
        menu_choice 3 "On demand (only for windows with the VRR rule)" "$iscur"
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose an option:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            1) O_VRR["$name"]="" ;;
            2) O_VRR["$name"]="always" ;;
            3) O_VRR["$name"]="on-demand" ;;
            *) warn "Choose 1, 2, 3 or 0." ;;
        esac
    done
}

backdrop_menu() {
    local name=$1 iscur val
    while true; do
        printf '\n'
        step "Backdrop color for $name"
        note "The backdrop color shows between workspaces and in the overview."
        printf '\n  %sCurrent: %s%s\n\n' "$A_DIM" "$(backdrop_desc "$name")" "$A_RESET"
        iscur=0
        [[ -z ${O_BACKDROP["$name"]:-} ]] && iscur=1
        menu_choice 1 "Automatic" "$iscur"
        menu_choice 2 "Custom color (for example #001100)" 0
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose an option:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            1) O_BACKDROP["$name"]="" ;;
            2)
                if ! ask_choice "Color (for example #001100):"; then printf '\n'; return; fi
                val=$CHOICE
                if [[ $val =~ ^#[0-9A-Fa-f]{6}$ ]]; then
                    O_BACKDROP["$name"]=$val
                else
                    warn "Use a color with a # and six hex digits, for example #001100."
                fi
                ;;
            *) warn "Choose 1, 2 or 0." ;;
        esac
    done
}

modeline_menu() {
    local name=$1 iscur val
    while true; do
        printf '\n'
        step "Modeline for $name"
        note "A modeline overrides the mode above."
        warn "An out-of-spec modeline can damage the display."
        printf '\n  %sCurrent: %s%s\n\n' "$A_DIM" "$(modeline_desc "$name")" "$A_RESET"
        iscur=0
        [[ -z ${O_MODELINE["$name"]:-} ]] && iscur=1
        menu_choice 1 "None (use the mode above)" "$iscur"
        menu_choice 2 "Custom modeline (advanced)" 0
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose an option:"; then return; fi
        case $CHOICE in
            0|"") return ;;
            1) O_MODELINE["$name"]="" ;;
            2)
                if ! ask_choice 'Modeline (for example: 173.00 1920 2048 2248 2576 1080 1083 1088 1120 "-hsync" "+vsync"):'; then
                    printf '\n'
                    return
                fi
                val=$CHOICE
                if [[ -z $val ]]; then continue; fi
                O_MODELINE["$name"]=$val
                ;;
            *) warn "Choose 1, 2 or 0." ;;
        esac
    done
}

edit_monitor() {
    local name=$1 meta x y
    while true; do
        printf '\n'
        step "Monitor $name"
        if [[ ${O_LIVE["$name"]:-0} == 1 ]]; then
            meta="${O_MAKE["$name"]:-} ${O_MODEL["$name"]:-}"
            meta=${meta#" "}
            meta=${meta%" "}
            [[ -n $meta ]] && note "Connected now: $meta"
            x=${O_CUR_X["$name"]:-}
            y=${O_CUR_Y["$name"]:-}
            note "Niri now: mode ${O_CURRENT_MODE["$name"]:-auto} · scale ${O_CUR_SCALE["$name"]:-auto} · ${O_CUR_TRANSFORM["$name"]:-normal} · position ${x:-auto},${y:-auto}"
            if [[ ${O_VRR_SUP["$name"]:-0} == 1 ]]; then
                note "Variable refresh rate: supported"
            else
                note "Variable refresh rate: not supported"
            fi
        else
            note "Connected now: no (not detected in this Niri session)"
        fi
        printf '\n'
        menu_choice 1 "Monitor: $(onoff "${O_ENABLED["$name"]:-1}")  (toggle)" 0
        menu_choice 2 "Mode: $(mode_desc "$name")" 0
        menu_choice 3 "Scale: $(scale_desc "$name")" 0
        menu_choice 4 "Rotation and flip: $(transform_desc "$name")" 0
        menu_choice 5 "Position: $(position_desc "$name")" 0
        menu_choice 6 "Focus at startup: $(onoff "${O_FOCUS["$name"]:-0}")  (toggle)" 0
        menu_choice 7 "Variable refresh rate: $(vrr_desc "$name")" 0
        menu_choice 8 "Backdrop color: $(backdrop_desc "$name")" 0
        menu_choice 9 "Modeline: $(modeline_desc "$name")" 0
        menu_choice r "Remove this monitor" 0
        menu_choice 0 "Back" 0
        if ! ask_choice "Choose an option:"; then return; fi
        case $CHOICE in
            1)
                if [[ ${O_ENABLED["$name"]:-1} == 1 ]]; then
                    O_ENABLED["$name"]=0
                else
                    O_ENABLED["$name"]=1
                fi
                ;;
            2) mode_menu "$name" ;;
            3) scale_menu "$name" ;;
            4) transform_menu "$name" ;;
            5) position_menu "$name" ;;
            6)
                if [[ ${O_FOCUS["$name"]:-0} == 1 ]]; then
                    O_FOCUS["$name"]=0
                else
                    O_FOCUS["$name"]=1
                fi
                ;;
            7) vrr_menu "$name" ;;
            8) backdrop_menu "$name" ;;
            9) modeline_menu "$name" ;;
            r|R)
                if ask_yes_no "Remove $name from the greeter config?"; then
                    local keep=() n
                    for n in "${OUTPUTS[@]}"; do
                        [[ $n == "$name" ]] || keep+=("$n")
                    done
                    if (( ${#keep[@]} == 0 )); then
                        OUTPUTS=()
                    else
                        OUTPUTS=("${keep[@]}")
                    fi
                    ok "Removed $name"
                    return
                fi
                printf '\n'
                ;;
            0|"") return ;;
            *) warn "Choose a number from the list." ;;
        esac
    done
}

add_monitor_menu() {
    local -a candidates=()
    local name cname match i
    for cname in "${LIVE_ORDER[@]}"; do
        if ! is_in_outputs "$cname"; then
            candidates+=("$cname")
        fi
    done

    while true; do
        printf '\n'
        step "Add a monitor"
        if (( ${#candidates[@]} > 0 )); then
            note "Connected monitors not in the config:"
            i=1
            for cname in "${candidates[@]}"; do
                menu_choice "$i" "$cname" 0
                ((i++))
            done
            printf '\n'
            note "Type a monitor number or name, or 0 to go back."
        else
            note "Type a monitor name (for example DP-1 or HDMI-A-1), or 0 to go back."
        fi
        if ! ask_choice "Monitor number or name:"; then return; fi
        if [[ -z $CHOICE || $CHOICE == 0 ]]; then
            return
        fi
        if [[ $CHOICE =~ ^[0-9]+$ ]]; then
            if (( ${#candidates[@]} > 0 && CHOICE >= 1 && CHOICE <= ${#candidates[@]} )); then
                name=${candidates[CHOICE - 1]}
            else
                warn "Choose a number from the list."
                continue
            fi
        else
            name=$CHOICE
        fi
        match=""
        for cname in "${LIVE_ORDER[@]}"; do
            if [[ ${cname,,} == ${name,,} ]]; then
                match=$cname
                break
            fi
        done
        [[ -n $match ]] && name=$match
        if is_in_outputs "$name"; then
            warn "$name is already in the config."
            continue
        fi
        OUTPUTS+=("$name")
        if [[ ${O_LIVE["$name"]:-0} == 1 ]]; then
            seed_live_state "$name" 0
            ok "Added $name"
        else
            init_manual_state "$name"
            ok "Added $name with automatic settings"
        fi
        return
    done
}

generate_config() {
    cat <<'EOF'
// Niri as the login screen's compositor (# Managed by `mandara greeter install`).
hotkey-overlay { skip-at-startup; }
prefer-no-csd
animations { off; }
spawn-at-startup "sh" "-c" "/usr/bin/mandara greeter; niri msg action quit --skip-confirmation"
window-rule { open-fullscreen true; }
EOF
    cat <<'EOF'

// Monitors for the login screen. Change them with:
//     ujust configure-greeter-monitors
// To see monitor names and modes in Niri, run:
//     niri msg outputs
EOF
    if (( ${#OUTPUTS[@]} == 0 )); then
        cat <<'EOF'

// No monitor blocks are set, so Niri uses its automatic layout.
EOF
        return 0
    fi

    local name mode ml sc tr px py vrr bg
    for name in "${OUTPUTS[@]}"; do
        printf '\noutput "%s" {\n' "$(kdl_esc "$name")"
        if [[ ${O_ENABLED["$name"]:-1} == 0 ]]; then
            printf '    off\n'
        else
            mode=${O_MODE["$name"]:-}
            if [[ -n $mode ]]; then
                if [[ ${O_MODE_CUSTOM["$name"]:-0} == 1 ]]; then
                    printf '    mode custom=true "%s"\n' "$mode"
                else
                    printf '    mode "%s"\n' "$mode"
                fi
            fi
            ml=${O_MODELINE["$name"]:-}
            if [[ -n $ml ]]; then
                printf '    modeline %s\n' "$ml"
            fi
            sc=${O_SCALE["$name"]:-}
            if [[ -n $sc ]]; then
                printf '    scale %s\n' "$sc"
            fi
            tr=${O_TRANSFORM["$name"]:-}
            if [[ -n $tr ]]; then
                printf '    transform "%s"\n' "$tr"
            fi
            px=${O_POS_X["$name"]:-}
            py=${O_POS_Y["$name"]:-}
            if [[ -n $px && -n $py ]]; then
                printf '    position x=%s y=%s\n' "$px" "$py"
            fi
            vrr=${O_VRR["$name"]:-}
            if [[ $vrr == always ]]; then
                printf '    variable-refresh-rate\n'
            elif [[ $vrr == on-demand ]]; then
                printf '    variable-refresh-rate on-demand=true\n'
            fi
            if [[ ${O_FOCUS["$name"]:-0} == 1 ]]; then
                printf '    focus-at-startup\n'
            fi
            bg=${O_BACKDROP["$name"]:-}
            if [[ -n $bg ]]; then
                printf '    backdrop-color "%s"\n' "$bg"
            fi
        fi
        printf '}\n'
    done
}

preview_config() {
    local tmp line
    tmp=$(make_temp) || {
        warn "Could not create a temporary file."
        return
    }
    generate_config > "$tmp"
    step "Greeter config preview"
    note "This is the file that will be saved to $GREETER_KDL"
    printf '\n'
    while IFS= read -r line; do
        printf '    %s\n' "$line"
    done < "$tmp"
    rm -f "$tmp"
}

save_config() {
    local tmp dir
    tmp=$(make_temp) || {
        warn "Could not create a temporary file."
        return 1
    }
    generate_config > "$tmp"
    if ! niri validate -c "$tmp" >/dev/null 2>&1; then
        err "The new greeter config is not valid. Nothing was changed."
        niri validate -c "$tmp" >&2 || true
        rm -f "$tmp"
        return 1
    fi
    if [[ -f $GREETER_KDL ]] && cmp -s "$tmp" "$GREETER_KDL"; then
        rm -f "$tmp"
        ok "The greeter config is already up to date."
        return 0
    fi

    step "Save the greeter config"
    if ! ask_yes_no "Save these settings to $GREETER_KDL?"; then
        printf '\n'
        rm -f "$tmp"
        note "Nothing was changed."
        return 1
    fi

    dir=$(dirname -- "$GREETER_KDL")
    if [[ -w $GREETER_KDL || -w $dir ]]; then
        if ! install -D -m 0644 "$tmp" "$GREETER_KDL"; then
            rm -f "$tmp"
            fail "Could not write $GREETER_KDL. Nothing was changed."
        fi
    else
        if ! command -v sudo >/dev/null 2>&1; then
            rm -f "$tmp"
            fail "sudo is not installed."
        fi
        note "You may be asked for the admin password."
        cmd "sudo -v"
        if ! sudo -v; then
            rm -f "$tmp"
            fail "sudo authentication failed. Nothing was changed."
        fi
        cmd "sudo install -m 0644 $GREETER_KDL"
        if ! sudo install -D -o root -g root -m 0644 "$tmp" "$GREETER_KDL"; then
            rm -f "$tmp"
            fail "Could not write $GREETER_KDL. Nothing was changed."
        fi
    fi
    rm -f "$tmp"
    ok "Saved $GREETER_KDL"
    note "Log out or reboot to see the new login screen."
    return 0
}

main() {
    local choice i name selected

    banner "Alyss greeter monitors" "Set the monitors for the Mandara login screen."
    note "These settings change the login screen only, not the desktop."

    step "Checks"
    if ! command -v niri >/dev/null 2>&1; then
        fail "niri was not found. This command only works on Alyss."
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        fail "python3 was not found. This command only works on Alyss."
    fi
    ok "Niri and Python are available"

    step "Detected monitors"
    load_live_outputs
    parse_existing_config
    if (( ${#OUTPUTS[@]} > 0 )); then
        ok "Loaded ${#OUTPUTS[@]} monitor(s) from $GREETER_KDL"
    elif (( ${#LIVE_ORDER[@]} > 0 )); then
        note "First setup: using your current Niri monitors as a starting point."
        seed_all_live
        ok "Detected ${#OUTPUTS[@]} connected monitor(s)"
    else
        fallback_connected_outputs
        if (( ${#OUTPUTS[@]} > 0 )); then
            note "First setup: using the connected monitors."
            ok "Detected ${#OUTPUTS[@]} connected monitor(s)"
        else
            warn "No monitors were detected. You can add one by name."
        fi
    fi

    while true; do
        printf '\n'
        step "Monitors for the login screen"
        if (( ${#OUTPUTS[@]} == 0 )); then
            note "No monitor blocks are set. Niri uses the automatic layout."
        else
            i=1
            for name in "${OUTPUTS[@]}"; do
                print_monitor_summary "$i" "$name"
                ((i++))
            done
        fi
        printf '\n'
        menu_choice a "Add a monitor" 0
        menu_choice p "Preview the greeter config" 0
        menu_choice s "Save and exit" 0
        menu_choice q "Exit without saving" 0
        if ! ask_choice "Choose a monitor number or a letter:"; then
            note "Cancelled. Nothing was changed."
            exit 0
        fi
        choice=$CHOICE
        case $choice in
            "")
                continue
                ;;
            a|A) add_monitor_menu ;;
            p|P) preview_config ;;
            s|S)
                if save_config; then
                    exit 0
                fi
                ;;
            q|Q)
                note "Cancelled. Nothing was changed."
                exit 0
                ;;
            *)
                if [[ $choice =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#OUTPUTS[@]} )); then
                    selected=${OUTPUTS[choice - 1]}
                    edit_monitor "$selected"
                else
                    warn "Choose a number from the list or a letter (a, p, s, q)."
                fi
                ;;
        esac
    done
}

main "$@"
