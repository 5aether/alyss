# Alyss Zsh configuration.
# Bundled plugins and defaults come from /usr/share/alyss/zsh and update with
# the system image. User plugins go in ~/.config/zsh/zsh_plugins.txt.

# --- Path and options -----------------------------------------------------
typeset -U path PATH
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    path=("$HOME/.local/bin" "$HOME/bin" $path)
fi
export PATH

HISTFILE="${XDG_STATE_HOME:-$HOME/.local/state}/zsh/history"
HISTSIZE=50000
SAVEHIST=50000
[[ -d "${HISTFILE:h}" ]] || mkdir -p "${HISTFILE:h}"
setopt AUTO_CD AUTO_PUSHD PUSHD_IGNORE_DUPS HIST_IGNORE_ALL_DUPS \
    HIST_REDUCE_BLANKS SHARE_HISTORY INC_APPEND_HISTORY EXTENDED_HISTORY \
    INTERACTIVE_COMMENTS PROMPT_SUBST NO_BEEP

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
export FZF_DEFAULT_OPTS='--height=60% --layout=reverse --border=rounded'
if command -v fzf >/dev/null 2>&1; then
    source <(fzf --zsh)
fi
if command -v zoxide >/dev/null 2>&1; then
    eval "$(zoxide init zsh)"
fi

# --- Aliases --------------------------------------------------------------
alias ls='eza --group-directories-first'
alias ll='eza --long --header --group-directories-first'
alias la='eza --long --all --header --group-directories-first'
alias lt='eza --tree --level=2 --group-directories-first'
alias cat='bat --paging=never --style=plain'
alias ..='cd ..'
alias ...='cd ../..'
alias df='df -h'
alias free='free -h'

# --- Prompt ---------------------------------------------------------------
if command -v starship >/dev/null 2>&1; then
    eval "$(starship init zsh)"
else
    PROMPT='%F{cyan}%~%f %# '
fi
