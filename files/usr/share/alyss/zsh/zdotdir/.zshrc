# Alyss Zsh configuration.
# Loaded for every user from /usr/share/alyss/zsh/zdotdir through ZDOTDIR in
# /etc/zshenv. The image owns this setup, so no user configuration is needed.
# Bundled plugins and defaults come from /usr/share/alyss/zsh and update with
# the system image. Optional personal plugins go in ~/.config/zsh/zsh_plugins.txt.

# --- Path and options -----------------------------------------------------
typeset -U path PATH
for dir in "$HOME/.local/bin" "$HOME/bin"; do
    if [[ ":$PATH:" != *":$dir:"* ]]; then
        path=("$dir" $path)
    fi
done
export PATH

HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history"
HISTSIZE=50000
SAVEHIST=50000
[[ -d "${HISTFILE:h}" ]] || mkdir -p "${HISTFILE:h}"
setopt AUTO_CD AUTO_PUSHD PUSHD_IGNORE_DUPS HIST_IGNORE_ALL_DUPS \
    HIST_REDUCE_BLANKS HIST_IGNORE_SPACE SHARE_HISTORY INC_APPEND_HISTORY \
    EXTENDED_HISTORY INTERACTIVE_COMMENTS PROMPT_SUBST NO_BEEP

# --- Mandara palette ------------------------------------------------------
# The user service alyss-shell-theme writes ~/.config/zsh/mandara.zsh,
# ~/.config/starship.toml and ~/.config/fastfetch/config.jsonc from the GTK4
# and kitty colors of the active Mandara look. Run it here as well when a
# theme source is newer than the generated files, so a new shell always uses
# the current look even if the user service has not run yet.
gen_zsh="$HOME/.config/zsh/mandara.zsh"
gen_starship="$HOME/.config/starship.toml"
gen_fastfetch="$HOME/.config/fastfetch/config.jsonc"
gen_bat="$HOME/.config/bat/themes/alyss.tmTheme"
theme_stale=0
if [[ ! -r "$gen_zsh" || ! -r "$gen_starship" || ! -r "$gen_fastfetch" ||
    ! -r "$gen_bat" ]]; then
    theme_stale=1
else
    for theme_source in \
        "$HOME/.config/gtk-4.0/noctalia.css" \
        "$HOME/.config/gtk-4.0/mandara-colors.css" \
        "$HOME/.config/gtk-3.0/noctalia.css" \
        "$HOME/.config/gtk-3.0/mandara-colors.css" \
        "$HOME/.config/kitty/themes/mandara.conf" \
        "$HOME/.config/kitty/themes/noctalia.conf"; do
        if [[ -r "$theme_source" ]]; then
            if [[ "$theme_source" -nt "$gen_zsh" ||
                "$theme_source" -nt "$gen_starship" ||
                "$theme_source" -nt "$gen_fastfetch" ||
                "$theme_source" -nt "$gen_bat" ]]; then
                theme_stale=1
                break
            fi
        fi
    done
fi
if (( theme_stale )); then
    /usr/libexec/alyss/shell-theme >/dev/null 2>&1 || true
fi
unset gen_zsh gen_starship gen_fastfetch gen_bat theme_stale theme_source
if [[ -r "$HOME/.config/zsh/mandara.zsh" ]]; then
    source "$HOME/.config/zsh/mandara.zsh"
else
    source /usr/share/alyss/zsh/default-colors.zsh
fi

# --- Completion -----------------------------------------------------------
# zsh-completions only adds its completions to fpath, so add it before
# compinit. fzf-tab then loads from the bundled plugins after compinit.
fpath+=(/usr/share/alyss/zsh/plugins/zsh-completions/src)
zcomp_cache="${XDG_CACHE_HOME:-$HOME/.cache}/zsh"
[[ -d "$zcomp_cache" ]] || mkdir -p "$zcomp_cache"
autoload -Uz compinit
compinit -i -d "$zcomp_cache/zcompdump-$ZSH_VERSION"
unset zcomp_cache

zstyle ':completion:*' menu select
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{yellow}-- %d --%f'
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' \
    'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
if [[ -n "${LS_COLORS:-}" ]]; then
    zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
fi

# --- Autosuggestions (set before the plugin loads) ------------------------
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=${ALYSS_COLOR_MUTED}"
ZSH_AUTOSUGGEST_STRATEGY=(history completion)

# --- Antidote plugins bundled with Alyss ----------------------------------
source /usr/share/alyss/zsh/plugins.zsh

# Personal plugins for Antidote (optional). Lines beginning with # are comments.
if [[ -r "$HOME/.config/zsh/zsh_plugins.txt" ]] &&
   grep -Eqv '^[[:space:]]*(#|$)' "$HOME/.config/zsh/zsh_plugins.txt"; then
    source /usr/share/alyss/zsh/antidote/antidote.zsh
    antidote load "$HOME/.config/zsh/zsh_plugins.txt"
fi

# --- Zsh plugin settings --------------------------------------------------
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down
bindkey '^[OA' history-substring-search-up
bindkey '^[OB' history-substring-search-down

typeset -gA ZSH_HIGHLIGHT_STYLES
ZSH_HIGHLIGHT_STYLES[default]='none'
ZSH_HIGHLIGHT_STYLES[command]="fg=${ALYSS_COLOR_ACCENT},bold"
ZSH_HIGHLIGHT_STYLES[builtin]="fg=${ALYSS_COLOR_BLUE}"
ZSH_HIGHLIGHT_STYLES[alias]="fg=${ALYSS_COLOR_ACCENT}"
ZSH_HIGHLIGHT_STYLES[function]="fg=${ALYSS_COLOR_ACCENT}"
ZSH_HIGHLIGHT_STYLES[hashed-command]="fg=${ALYSS_COLOR_ACCENT}"
ZSH_HIGHLIGHT_STYLES[precommand]="fg=${ALYSS_COLOR_MAGENTA}"
ZSH_HIGHLIGHT_STYLES[path]="fg=${ALYSS_COLOR_BLUE},underline"
ZSH_HIGHLIGHT_STYLES[path_pathseparator]="fg=${ALYSS_COLOR_MUTED}"
ZSH_HIGHLIGHT_STYLES[single-quoted-argument]="fg=${ALYSS_COLOR_YELLOW}"
ZSH_HIGHLIGHT_STYLES[double-quoted-argument]="fg=${ALYSS_COLOR_YELLOW}"
ZSH_HIGHLIGHT_STYLES[dollar-quoted-argument]="fg=${ALYSS_COLOR_YELLOW}"
ZSH_HIGHLIGHT_STYLES[globbing]="fg=${ALYSS_COLOR_MAGENTA}"
ZSH_HIGHLIGHT_STYLES[history-expansion]="fg=${ALYSS_COLOR_MAGENTA}"
ZSH_HIGHLIGHT_STYLES[comment]="fg=${ALYSS_COLOR_MUTED}"
ZSH_HIGHLIGHT_STYLES[commandseparator]="fg=${ALYSS_COLOR_MUTED}"
ZSH_HIGHLIGHT_STYLES[redirection]="fg=${ALYSS_COLOR_RED},bold"
ZSH_HIGHLIGHT_STYLES[unknown-token]="fg=${ALYSS_COLOR_RED},bold"

zstyle ':fzf-tab:*' use-fzf-default-opts yes
zstyle ':fzf-tab:complete:cd:*' fzf-preview 'eza -1 --color=always --group-directories-first $realpath'

# --- Tools ----------------------------------------------------------------
# alyss-shell-theme writes a bat theme from the Mandara palette, with colored
# line numbers, header and borders. "ansi" is the fallback until it exists.
export BAT_THEME='alyss'
if [[ ! -r "$HOME/.config/bat/themes/alyss.tmTheme" ]]; then
    BAT_THEME='ansi'
fi

# Match eza colors to the Mandara palette.
_alyss_sgr() {
    local hex=${1#\#} weight=${2:-}
    REPLY="38;2;$(( 16#${hex[1,2]} ));$(( 16#${hex[3,4]} ));$(( 16#${hex[5,6]} ))"
    [[ -n "$weight" ]] && REPLY="${weight};${REPLY}"
}
_alyss_eza_add() {
    _alyss_sgr "$2" "${3:-}"
    EZA_COLORS+="${EZA_COLORS:+:}$1=$REPLY"
}
EZA_COLORS=''
_alyss_eza_add di "$ALYSS_COLOR_ACCENT" 1
_alyss_eza_add ln "$ALYSS_COLOR_CYAN"
_alyss_eza_add ex "$ALYSS_COLOR_GREEN"
_alyss_eza_add pi "$ALYSS_COLOR_YELLOW"
_alyss_eza_add so "$ALYSS_COLOR_MAGENTA"
_alyss_eza_add bd "$ALYSS_COLOR_YELLOW" 1
_alyss_eza_add cd "$ALYSS_COLOR_YELLOW" 1
_alyss_eza_add su "$ALYSS_COLOR_RED"
_alyss_eza_add sg "$ALYSS_COLOR_RED"
_alyss_eza_add tw "$ALYSS_COLOR_BLUE" 1
_alyss_eza_add ow "$ALYSS_COLOR_BLUE" 1
_alyss_eza_add or "$ALYSS_COLOR_RED"
_alyss_eza_add hd "$ALYSS_COLOR_ACCENT" 1
_alyss_eza_add lp "$ALYSS_COLOR_CYAN"
_alyss_eza_add da "$ALYSS_COLOR_MUTED"
_alyss_eza_add xx "$ALYSS_COLOR_MUTED"
_alyss_eza_add uu "$ALYSS_COLOR_ACCENT" 1
_alyss_eza_add un "$ALYSS_COLOR_FG"
_alyss_eza_add gu "$ALYSS_COLOR_CYAN"
_alyss_eza_add gn "$ALYSS_COLOR_FG"
_alyss_eza_add lc "$ALYSS_COLOR_MUTED"
_alyss_eza_add lm "$ALYSS_COLOR_MUTED"
_alyss_eza_add ur "$ALYSS_COLOR_BLUE"
_alyss_eza_add uw "$ALYSS_COLOR_BLUE"
_alyss_eza_add ux "$ALYSS_COLOR_GREEN"
_alyss_eza_add ue "$ALYSS_COLOR_BLUE"
_alyss_eza_add gr "$ALYSS_COLOR_BLUE"
_alyss_eza_add gw "$ALYSS_COLOR_BLUE"
_alyss_eza_add gx "$ALYSS_COLOR_GREEN"
_alyss_eza_add tr "$ALYSS_COLOR_RED"
_alyss_eza_add tw "$ALYSS_COLOR_RED"
_alyss_eza_add tx "$ALYSS_COLOR_RED"
_alyss_eza_add sn "$ALYSS_COLOR_GREEN"
_alyss_eza_add sb "$ALYSS_COLOR_GREEN"
_alyss_eza_add ga "$ALYSS_COLOR_GREEN"
_alyss_eza_add gm "$ALYSS_COLOR_YELLOW"
_alyss_eza_add gd "$ALYSS_COLOR_RED"
_alyss_eza_add gv "$ALYSS_COLOR_CYAN"
_alyss_eza_add gt "$ALYSS_COLOR_MAGENTA"
export EZA_COLORS
unset -f _alyss_eza_add _alyss_sgr

export FZF_DEFAULT_OPTS="--height=60% --layout=reverse --border=rounded --color=bg+:${ALYSS_COLOR_SURFACE},bg:${ALYSS_COLOR_BG},fg:${ALYSS_COLOR_FG},fg+:${ALYSS_COLOR_FG},hl:${ALYSS_COLOR_ACCENT},hl+:${ALYSS_COLOR_ACCENT},header:${ALYSS_COLOR_ACCENT},info:${ALYSS_COLOR_BLUE},pointer:${ALYSS_COLOR_ACCENT},marker:${ALYSS_COLOR_GREEN},prompt:${ALYSS_COLOR_ACCENT},spinner:${ALYSS_COLOR_YELLOW}"
if command -v fzf >/dev/null 2>&1; then
    source <(fzf --zsh)
fi
if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init zsh)"
fi

# --- Aliases and helpers --------------------------------------------------
alias ls='eza --long --header --group-directories-first --smart-group --classify=auto --icons=auto --color=auto --time-style=long-iso'
alias cat='bat --paging=never --style=auto'
alias tree='eza --tree --level=1 --group-directories-first --classify=auto --icons=auto --color=auto'
alias ..='cd ..'
alias ...='cd ../..'
alias df='df -h'
alias ports='ss -tulpn'
reload() {
    exec zsh
}

mkcd() {
    mkdir -p -- "$1" && cd -- "$1"
}

# --- Prompt ---------------------------------------------------------------
if command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
else
    PROMPT='%F{blue}%~%f %# '
fi

# --- Kitty shell integration ----------------------------------------------
# kitty sets ZDOTDIR to its own shell-integration directory, but /etc/zshenv
# replaces it with the Alyss directory so this configuration always loads.
# Load kitty's integration here to keep prompt marks, titles and cwd tracking.
if [[ -o interactive && -n ${KITTY_SHELL_INTEGRATION:-} ]]; then
    kitty_integration="${KITTY_INSTALLATION_DIR:-/usr/lib64/kitty}/shell-integration/zsh/kitty-integration"
    if [[ -r "$kitty_integration" ]]; then
        autoload -Uz -- "$kitty_integration"
        kitty-integration
        unfunction -- kitty-integration
    fi
    unset kitty_integration
fi
