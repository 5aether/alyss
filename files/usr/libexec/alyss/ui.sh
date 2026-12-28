# shellcheck shell=bash
# Look and feel shared by the Alyss commands. It matches alyss-update. Sourced, not run.

# Print the GTK accent color as "r;g;b", like alyss-update. ALYSS_ACCENT passes
# the color from the user session to a command that runs as root with pkexec.
alyss_accent() {
    local rgb=${ALYSS_ACCENT:-} out name
    local rgb_re='^[0-9]+;[0-9]+;[0-9]+$'
    local re='<<?[[:space:]]*\([[:space:]]*([0-9.]+)[[:space:]]*,[[:space:]]*([0-9.]+)[[:space:]]*,[[:space:]]*([0-9.]+)[[:space:]]*\)[[:space:]]*>>?'
    if [[ $rgb =~ $rgb_re ]]; then
        printf '%s\n' "$rgb"
        return 0
    fi
    if command -v gdbus >/dev/null 2>&1; then
        out=$(gdbus call --session \
            --dest org.freedesktop.portal.Desktop \
            --object-path /org/freedesktop/portal/desktop \
            --method org.freedesktop.portal.Settings.Read \
            org.freedesktop.appearance accent-color 2>/dev/null) || out=""
        if [[ $out =~ $re ]]; then
            awk -v r="${BASH_REMATCH[1]}" -v g="${BASH_REMATCH[2]}" -v b="${BASH_REMATCH[3]}" \
                'BEGIN { printf "%d;%d;%d\n", r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5 }'
            return 0
        fi
    fi
    if command -v gsettings >/dev/null 2>&1; then
        out=$(gsettings get org.gnome.desktop.interface accent-color 2>/dev/null) || out=""
        name=${out//[\'\"]/}
        case $name in
            blue) rgb='53;132;228' ;;
            teal) rgb='33;144;164' ;;
            green) rgb='58;148;74' ;;
            yellow) rgb='200;136;0' ;;
            orange) rgb='237;91;0' ;;
            red) rgb='230;45;66' ;;
            pink) rgb='213;97;153' ;;
            purple) rgb='145;65;172' ;;
            slate) rgb='111;131;150' ;;
            *) rgb='' ;;
        esac
        if [[ -n $rgb ]]; then
            printf '%s\n' "$rgb"
            return 0
        fi
    fi
    printf '110;170;255\n'
}

# Colors only when the output is a terminal and NO_COLOR is not set, like
# alyss-update. ALYSS_COLOR=1 or 0 passes the choice to a root command.
if [[ -n ${ALYSS_COLOR:-} ]]; then
    A_COLOR=$ALYSS_COLOR
elif [[ -t 1 && -z ${NO_COLOR+x} ]]; then
    A_COLOR=1
else
    A_COLOR=0
fi

A_RGB='' A_ACCENT='' A_BOLD='' A_DIM='' A_GREEN='' A_RED='' A_YELLOW='' A_RESET=''
if (( A_COLOR )); then
    A_RGB=$(alyss_accent)
    IFS=';' read -r a_r a_g a_b <<<"$A_RGB"
    A_ACCENT=$'\033[38;2;'"${a_r};${a_g};${a_b}m"
    A_BOLD=$'\033[1m'
    A_DIM=$'\033[2m'
    A_GREEN=$'\033[38;2;120;220;150m'
    A_RED=$'\033[38;2;255;120;120m'
    A_YELLOW=$'\033[38;2;245;200;120m'
    A_RESET=$'\033[0m'
fi

banner() {
    local title=$1 subtitle=${2:-}
    printf '%s✦%s %s%s%s\n' "$A_ACCENT" "$A_RESET" "$A_BOLD$A_ACCENT" "$title" "$A_RESET"
    if [[ -n $subtitle ]]; then
        printf '  %s%s%s\n' "$A_DIM" "$subtitle" "$A_RESET"
    fi
    printf '\n'
}

step() { printf '\n%s▸ %s%s\n' "$A_BOLD" "$*" "$A_RESET"; }
note() { printf '  %s•%s %s\n' "$A_DIM" "$A_RESET" "$*"; }
ok() { printf '  %s✓%s %s\n' "$A_GREEN" "$A_RESET" "$*"; }
warn() { printf '  %s!%s %s\n' "$A_YELLOW" "$A_RESET" "$*" >&2; }
cmd() { printf '  %s$ %s%s\n' "$A_DIM" "$*" "$A_RESET"; }
err() { printf '%s✗ Error:%s %s\n' "$A_RED" "$A_RESET" "$*" >&2; }
fail() {
    err "$*"
    exit 1
}

# Ask a yes/no question. Only "y" or "yes" answers yes.
ask_yes_no() {
    local answer=""
    printf '  %s%s%s [y/N] ' "$A_BOLD" "$1" "$A_RESET"
    if ! read -r answer; then
        printf '\n'
        return 1
    fi
    answer=${answer//[[:space:]]/}
    answer=${answer,,}
    [[ $answer == y || $answer == yes ]]
}
