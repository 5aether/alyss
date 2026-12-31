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
# The user service alyss-shell-theme writes ~/.config/zsh/mandara.zsh and
# ~/.config/starship.toml from the GTK4 and kitty colors of the active
# Mandara look. Run it here as well if the shell starts before the service.
if [[ ! -r "$HOME/.config/zsh/mandara.zsh" || ! -r "$HOME/.config/starship.toml" ]]; then
    /usr/libexec/alyss/shell-theme >/dev/null 2>&1 || true
fi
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
ZSH_HIGHLIGHT_STYLES[command]="fg=${ALYSS_COLOR_GREEN},bold"
ZSH_HIGHLIGHT_STYLES[builtin]="fg=${ALYSS_COLOR_CYAN}"
ZSH_HIGHLIGHT_STYLES[alias]="fg=${ALYSS_COLOR_GREEN}"
ZSH_HIGHLIGHT_STYLES[function]="fg=${ALYSS_COLOR_GREEN}"
ZSH_HIGHLIGHT_STYLES[hashed-command]="fg=${ALYSS_COLOR_GREEN}"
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
export BAT_THEME='base16'
export FZF_DEFAULT_OPTS="--height=60% --layout=reverse --border=rounded --color=bg+:${ALYSS_COLOR_SURFACE},bg:${ALYSS_COLOR_BG},fg:${ALYSS_COLOR_FG},fg+:${ALYSS_COLOR_FG},hl:${ALYSS_COLOR_ACCENT},hl+:${ALYSS_COLOR_ACCENT},header:${ALYSS_COLOR_YELLOW},info:${ALYSS_COLOR_CYAN},pointer:${ALYSS_COLOR_MAGENTA},marker:${ALYSS_COLOR_GREEN},prompt:${ALYSS_COLOR_ACCENT},spinner:${ALYSS_COLOR_YELLOW}"
if command -v fzf >/dev/null 2>&1; then
    source <(fzf --zsh)
fi
if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init zsh)"
fi

# --- Aliases and helpers --------------------------------------------------
alias ls='eza --group-directories-first'
alias ll='eza --long --header --group-directories-first'
alias la='eza --long --all --header --group-directories-first'
alias lt='eza --tree --level=2 --group-directories-first'
alias cat='bat --paging=never --style=plain'
alias ..='cd ..'
alias ...='cd ../..'
alias df='df -h'
alias free='free -h'
alias top='btop'
alias tree='eza --tree --group-directories-first'
alias ip='ip -color=auto'
alias ports='ss -tulpn'
alias g='git'
alias gs='git status --short --branch'
alias gd='git diff'
alias gl='git log --oneline --graph --decorate -20'
alias ga='git add'
alias gc='git commit'
alias gp='git push'
alias gpl='git pull'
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
    PROMPT='%F{cyan}%~%f %# '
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
