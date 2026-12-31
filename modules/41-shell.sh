#!/usr/bin/env bash
# Build the static Antidote plugin loader and check the Zsh, Starship, kitty
# and Mandara shell integration. Runs after module 40 copies files/.
set -euo pipefail

antidote=/usr/share/alyss/zsh/antidote/antidote.zsh
plugins_file=/usr/share/alyss/zsh/zsh_plugins.txt
plugins_static=/usr/share/alyss/zsh/plugins.zsh

required_files=(
    /usr/bin/zsh
    /usr/bin/starship
    /usr/bin/fzf
    /usr/bin/zoxide
    /usr/bin/eza
    /usr/bin/bat
    /usr/bin/rg
    /usr/bin/fd
    /usr/bin/btop
    "${antidote}"
    "${plugins_file}"
    /usr/share/alyss/zsh/default-colors.zsh
    /usr/share/alyss/starship/starship.toml.in
    /usr/share/alyss/fastfetch/config.jsonc.in
    /usr/share/alyss/bat/alyss.tmTheme.in
    /etc/fastfetch/config.jsonc
    /usr/libexec/alyss/shell-theme
    /usr/libexec/alyss/kitty-theme-include
    /usr/libexec/alyss/default-shell
    /usr/lib/systemd/system/alyss-default-shell.service
    /etc/xdg/kitty/kitty.conf
    /usr/share/alyss/kitty/copy-clean.py
    /usr/share/fonts/geist-mono-nerd/GeistMonoNerdFont-Regular.otf
    /usr/share/licenses/geist-mono-nerd/LICENSE
    /etc/fonts/conf.d/99-alyss-fonts.conf
    /usr/share/alyss/fonts/alyss-fonts.conf
    /usr/share/alyss/fonts/flatpak-fonts.conf
    /etc/zshenv
    /etc/zshrc
    /usr/share/alyss/zsh/zdotdir/.zshrc
    /etc/skel/.config/zsh/zsh_plugins.txt
)
for path in "${required_files[@]}"; do
    if [[ ! -f "${path}" ]]; then
        echo "ERROR: missing shell file: ${path}" >&2
        exit 1
    fi
done

for helper in \
    /usr/libexec/alyss/shell-theme \
    /usr/libexec/alyss/kitty-theme-include \
    /usr/libexec/alyss/default-shell; do
    if [[ ! -x "${helper}" ]]; then
        echo "ERROR: shell helper is not executable: ${helper}" >&2
        exit 1
    fi
done

# Existing users that still log in with bash move to zsh at the first boot.
if [[ ! -x /usr/bin/usermod ]]; then
    echo "ERROR: usermod is missing" >&2
    exit 1
fi
systemctl enable alyss-default-shell.service
if [[ ! -L /etc/systemd/system/multi-user.target.wants/alyss-default-shell.service ]]; then
    echo "ERROR: alyss-default-shell.service is not enabled" >&2
    exit 1
fi

if [[ ! -x /usr/bin/zsh ]] || ! grep -qx '/usr/bin/zsh' /etc/shells; then
    echo "ERROR: zsh is not a valid login shell" >&2
    exit 1
fi
if ! grep -qx 'SHELL=/usr/bin/zsh' /etc/default/useradd 2>/dev/null; then
    echo "ERROR: zsh is not the default shell for new users" >&2
    exit 1
fi
if ! grep -qx 'ZDOTDIR=/usr/share/alyss/zsh/zdotdir' /etc/zshenv; then
    echo "ERROR: /etc/zshenv does not set ZDOTDIR to the image configuration" >&2
    exit 1
fi
if [[ "$(env -u ZDOTDIR zsh -c 'print -r -- "${ZDOTDIR:-}"')" != /usr/share/alyss/zsh/zdotdir ]]; then
    echo "ERROR: zsh does not read ZDOTDIR from /etc/zshenv" >&2
    exit 1
fi
# kitty exports ZDOTDIR pointing at its shell integration. The image must still
# select its own configuration, or kitty sessions would not load bash-free
# Zsh setup and plugins.
if [[ "$(ZDOTDIR=/usr/lib64/kitty/shell-integration/zsh zsh -c 'print -r -- "${ZDOTDIR:-}"')" != /usr/share/alyss/zsh/zdotdir ]]; then
    echo "ERROR: zsh keeps the kitty ZDOTDIR instead of the image configuration" >&2
    exit 1
fi
for file in \
    /etc/skel/.bashrc /etc/skel/.bash_profile /etc/skel/.bash_logout \
    /etc/skel/.zshrc /etc/skel/.zprofile; do
    if [[ -e "${file}" ]]; then
        echo "ERROR: shell startup file left for new users: ${file}" >&2
        exit 1
    fi
done
if ! grep -q '^geninclude /usr/libexec/alyss/kitty-theme-include' /etc/xdg/kitty/kitty.conf; then
    echo "ERROR: kitty does not include the Mandara theme helper" >&2
    exit 1
fi
if ! grep -q '^map ctrl+shift+c kitten /usr/share/alyss/kitty/copy-clean.py$' /etc/xdg/kitty/kitty.conf; then
    echo "ERROR: kitty does not use the clean copy helper" >&2
    exit 1
fi
if ! grep -q '^font_family[[:space:]]*GeistMono Nerd Font$' /etc/xdg/kitty/kitty.conf; then
    echo "ERROR: kitty does not use GeistMono Nerd Font as terminal font" >&2
    exit 1
fi

# Fonts: Inter for every GUI, GeistMono Nerd Font for terminals, and Noto for
# symbols, styled Unicode letters, emoji and CJK text. Fontconfig picks them
# from the generic families, so every app sees them without a per-app setting.
fc-cache -f >/dev/null 2>&1 || true
font_families="$(fc-list : family | tr ',' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | sort -u)"
for family in \
    'Inter' 'GeistMono Nerd Font' 'Noto Sans' 'Noto Sans Math' \
    'Noto Sans Symbols' 'Noto Sans Symbols 2' 'Noto Emoji' \
    'Noto Color Emoji' 'Noto Sans CJK SC'; do
    if ! grep -Fqx "${family}" <<< "${font_families}"; then
        echo "ERROR: missing font family: ${family}" >&2
        exit 1
    fi
done
for check in \
    'sans-serif:Inter' 'system-ui:Inter' 'Cantarell:Inter' \
    'Adwaita Sans:Inter' 'monospace:GeistMono Nerd Font' \
    'Adwaita Sans Mono:GeistMono Nerd Font' \
    'Geist Mono:GeistMono Nerd Font' 'emoji:Noto Color Emoji'; do
    pattern="${check%%:*}"
    expected="${check#*:}"
    matched="$(fc-match -f '%{family}' "${pattern}" 2>/dev/null || true)"
    if [[ "${matched}" != *"${expected}"* ]]; then
        echo "ERROR: fontconfig maps ${pattern} to '${matched}', expected ${expected}" >&2
        exit 1
    fi
done
# Flatpak apps use the runtime fontconfig. The wrapper includes it and the
# Alyss defaults, and the Flatpak override mounts that directory and sets
# FONTCONFIG_FILE. Check the same wrapper here.
python3 -c 'import sys, xml.etree.ElementTree as ET; ET.parse(sys.argv[1])' \
    /usr/share/alyss/fonts/alyss-fonts.conf
python3 -c 'import sys, xml.etree.ElementTree as ET; ET.parse(sys.argv[1])' \
    /usr/share/alyss/fonts/flatpak-fonts.conf
if ! grep -q 'ENV_LINE = "FONTCONFIG_FILE=/usr/share/alyss/fonts/flatpak-fonts.conf"' \
    /usr/libexec/alyss/flatpak-preinstall ||
    ! grep -q '"/usr/share/alyss/fonts:ro"' \
    /usr/libexec/alyss/flatpak-preinstall; then
    echo "ERROR: Flatpak does not use the Alyss font defaults" >&2
    exit 1
fi
for check in \
    'monospace:GeistMono Nerd Font' 'sans-serif:Inter' \
    'Cantarell:Inter'; do
    pattern="${check%%:*}"
    expected="${check#*:}"
    with_wrapper="$(FONTCONFIG_FILE=/usr/share/alyss/fonts/flatpak-fonts.conf \
        fc-match -f '%{family}' "${pattern}" 2>/dev/null || true)"
    if [[ "${with_wrapper}" != *"${expected}"* ]]; then
        echo "ERROR: Flatpak fontconfig maps ${pattern} to '${with_wrapper}', expected ${expected}" >&2
        exit 1
    fi
done
for sample in '1D400:Noto Sans Math' '2460:Noto Sans Symbols' '1F600:Noto Color Emoji'; do
    codepoint="${sample%%:*}"
    expected="${sample#*:}"
    if ! fc-list ":charset=${codepoint}" family | grep -Fq "${expected}"; then
        echo "ERROR: missing ${expected} glyph coverage for U+${codepoint}" >&2
        exit 1
    fi
done
# bat draws line numbers, header and borders as text, so a plain kitty copy
# includes them. The kitten removes only those decorations.
python3 - <<'PY'
import sys
import types

handler = types.ModuleType('kittens.tui.handler')
handler.result_handler = lambda **kw: (lambda fn: fn)
kitty = types.ModuleType('kitty')
boss = types.ModuleType('kitty.boss')
boss.Boss = object
clipboard = types.ModuleType('kitty.clipboard')
clipboard.set_clipboard_string = lambda value: None
clipboard.set_primary_selection = lambda value: None
kittens = types.ModuleType('kittens')
tui = types.ModuleType('kittens.tui')
sys.modules.update({
    'kitty': kitty,
    'kitty.boss': boss,
    'kitty.clipboard': clipboard,
    'kittens': kittens,
    'kittens.tui': tui,
    'kittens.tui.handler': handler,
})
ns = {'__name__': 'kitten'}
with open('/usr/share/alyss/kitty/copy-clean.py') as stream:
    exec(compile(stream.read(), 'copy-clean.py', 'exec'), ns)
strip = ns['strip_bat_decorations']
decorated = (
    '─────┬─────────\n'
    '     │ File: x\n'
    '─────┼─────────\n'
    '   1 │ line one\n'
    '   2 + │ line two\n'
    '     │ continued\n'
    '─────┴─────────'
)
if strip(decorated) != 'line one\nline twocontinued':
    raise SystemExit('ERROR: the copy helper keeps the bat decorations')
if strip('line one\nline two\n') != 'line one\nline two\n':
    raise SystemExit('ERROR: the copy helper changes plain text')
PY
for watch in \
    'PathChanged=%h/.config/gtk-4.0' \
    'PathChanged=%h/.config/gtk-3.0' \
    'PathChanged=%h/.config/kitty/themes' \
    'PathChanged=%h/.config/mandara/generated'; do
    if ! grep -qxF "${watch}" /usr/lib/systemd/user/alyss-shell-theme.path; then
        echo "ERROR: the shell theme watcher misses: ${watch}" >&2
        exit 1
    fi
done

check_plugin() {
    local name=$1 entry=$2
    local dir="/usr/share/alyss/zsh/plugins/${name}"
    if [[ ! -f "${dir}/${entry}" ]]; then
        echo "ERROR: plugin ${name} is missing ${entry}" >&2
        exit 1
    fi
}
check_plugin fzf-tab fzf-tab.plugin.zsh
check_plugin zsh-autosuggestions zsh-autosuggestions.plugin.zsh
check_plugin zsh-history-substring-search zsh-history-substring-search.plugin.zsh
check_plugin zsh-autopair autopair.plugin.zsh
check_plugin zsh-you-should-use you-should-use.plugin.zsh
check_plugin zsh-syntax-highlighting zsh-syntax-highlighting.plugin.zsh
check_plugin zsh-completions zsh-completions.plugin.zsh
if [[ ! -d /usr/share/alyss/zsh/plugins/zsh-completions/src ]]; then
    echo "ERROR: zsh-completions has no src directory" >&2
    exit 1
fi

# Downloaded sources are unpacked from tarballs: no git repository may ship.
if find /usr/share/alyss/zsh -name .git -print -quit | grep -q .; then
    echo "ERROR: a git repository is left under /usr/share/alyss/zsh" >&2
    exit 1
fi

workdir=$(mktemp -d)
trap 'rm -rf "${workdir}"' EXIT

# Assemble the static plugin loader with Antidote. All bundles are local
# directories, so no network or git clone happens here.
HOME="${workdir}" zsh -f -c \
    "source '${antidote}'; antidote bundle < '${plugins_file}'" > "${workdir}/plugins.zsh"
for name in fzf-tab zsh-autosuggestions zsh-history-substring-search \
    zsh-autopair zsh-you-should-use zsh-syntax-highlighting; do
    if ! grep -q "plugins/${name}/" "${workdir}/plugins.zsh"; then
        echo "ERROR: Antidote did not load plugin ${name}" >&2
        exit 1
    fi
done
install -m 0644 "${workdir}/plugins.zsh" "${plugins_static}"

for file in \
    /etc/zshenv \
    /usr/share/alyss/zsh/zdotdir/.zshrc \
    /usr/share/alyss/zsh/default-colors.zsh \
    "${plugins_static}"; do
    zsh -n "${file}"
done

# Check the theme generator with a clean home: it must use the static Mandara
# fallback, write all generated files and leave no template placeholder behind.
test_home="${workdir}/home"
mkdir -p "${test_home}"
HOME="${test_home}" /usr/libexec/alyss/shell-theme
for file in \
    "${test_home}/.config/zsh/mandara.zsh" \
    "${test_home}/.config/starship.toml" \
    "${test_home}/.config/fastfetch/config.jsonc" \
    "${test_home}/.config/bat/themes/alyss.tmTheme"; do
    if [[ ! -s "${file}" ]]; then
        echo "ERROR: shell-theme did not write ${file}" >&2
        exit 1
    fi
done
zsh -n "${test_home}/.config/zsh/mandara.zsh"
python3 -m json.tool "${test_home}/.config/fastfetch/config.jsonc" >/dev/null
python3 -c 'import sys, xml.etree.ElementTree as ET; ET.parse(sys.argv[1])' \
    "${test_home}/.config/bat/themes/alyss.tmTheme"
if grep -Eq '@[A-Z_]+@' \
    "${test_home}/.config/starship.toml" \
    "${test_home}/.config/fastfetch/config.jsonc" \
    "${test_home}/.config/bat/themes/alyss.tmTheme"; then
    echo "ERROR: shell-theme left a placeholder in a generated file" >&2
    exit 1
fi
grep -q "^typeset -g ALYSS_COLOR_ACCENT='#" "${test_home}/.config/zsh/mandara.zsh"
grep -q 'fg:accent' "${test_home}/.config/starship.toml"
if grep -q 'fg:green' "${test_home}/.config/starship.toml"; then
    echo "ERROR: the Starship prompt does not follow the Mandara accent color" >&2
    exit 1
fi
grep -q '38;2;' "${test_home}/.config/fastfetch/config.jsonc"
if [[ "$(HOME="${test_home}" bat --list-themes 2>/dev/null)" != *alyss* ]]; then
    echo "ERROR: bat does not load the Mandara theme" >&2
    exit 1
fi
grep -q '<string>alyss</string>' "${test_home}/.config/bat/themes/alyss.tmTheme"
grep -q '<key>gutterForeground</key>' "${test_home}/.config/bat/themes/alyss.tmTheme"

# The shell must follow the colors Mandara writes, not only the fallback.
mkdir -p \
    "${test_home}/.config/gtk-4.0" \
    "${test_home}/.config/gtk-3.0" \
    "${test_home}/.config/kitty/themes"
cat > "${test_home}/.config/gtk-4.0/noctalia.css" <<'CSS'
@define-color window_bg_color #141218;
@define-color window_fg_color #e6e0e9;
@define-color accent_bg_color #cfbdfe;
@define-color accent_fg_color #36265d;
@define-color card_bg_color #211f24;
CSS
printf '@import url("noctalia.css");\n' > "${test_home}/.config/gtk-4.0/gtk.css"
cat > "${test_home}/.config/kitty/themes/noctalia.conf" <<'CONF'
background #141218
foreground #e6e0e9
cursor #cfbdfe
cursor_text_color #36265d
color8 #948f99
color9 #ff9cac
color10 #68d7a1
color11 #eeb154
color12 #a1baff
color13 #dda4f7
color14 #37d2f2
CONF
HOME="${test_home}" /usr/libexec/alyss/shell-theme
grep -qx "typeset -g ALYSS_COLOR_ACCENT='#cfbdfe'" \
    "${test_home}/.config/zsh/mandara.zsh"
grep -q '^accent = "#cfbdfe"' "${test_home}/.config/starship.toml"
grep -q '38;2;207;189;254' "${test_home}/.config/fastfetch/config.jsonc"
grep -q '<string>#cfbdfe</string>' "${test_home}/.config/bat/themes/alyss.tmTheme"

# A new interactive shell must refresh the generated colors when a Mandara
# theme file is newer than the generated files, and ignore an old ~/.zshrc
# (for example from zsh-newuser-install).
sleep 1
sed -i 's/#cfbdfe/#b4a0ff/' "${test_home}/.config/gtk-4.0/noctalia.css"
printf 'HOME_ZSHRC_LOADED=1\n' > "${test_home}/.zshrc"
set +e
env -u ZDOTDIR HOME="${test_home}" zsh -i -c '
    [[ -z "${HOME_ZSHRC_LOADED:-}" ]] || exit 10
    [[ "${PROMPT}" == *starship* ]] || exit 12
    (( $+functions[prompt_starship_precmd] )) || exit 13
    (( $+functions[_zsh_autosuggest_start] )) || exit 14
    (( $+functions[history-substring-search-up] )) || exit 15
    (( $+functions[_zsh_highlight] )) || exit 16
    [[ "$(alias ls)" == *eza* ]] || exit 17
    [[ "$(alias cat)" == *bat* ]] || exit 18
    [[ -n "${EZA_COLORS:-}" ]] || exit 19
    [[ "${BAT_THEME:-}" == alyss ]] || exit 20
    [[ -s "$HOME/.config/fastfetch/config.jsonc" ]] || exit 21
    [[ "$(alias tree)" == *eza* && "$(alias tree)" == *'--level=1'* ]] || exit 22
    [[ -s "$HOME/.config/bat/themes/alyss.tmTheme" ]] || exit 23
    for removed in g gs gd gl ga gc gp gpl ip top free; do
        alias "${removed}" >/dev/null 2>&1 && exit 24
    done
    exit 0
' </dev/null >/tmp/alyss-zsh-test.out 2>&1
zsh_status=$?
set -e
if (( zsh_status != 0 )); then
    echo "ERROR: Zsh does not load the image configuration (status ${zsh_status})" >&2
    cat /tmp/alyss-zsh-test.out >&2
    exit 1
fi
grep -qx "typeset -g ALYSS_COLOR_ACCENT='#b4a0ff'" \
    "${test_home}/.config/zsh/mandara.zsh"
