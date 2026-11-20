# ============================================================================
#  .zshrc — simple, znap-managed
# ============================================================================
#  Symlinked to ~/.zshrc by stow (dotfiles/common/zshrc). Edit this file only.
#
#  Plugins are cloned once by znap into $ZNAP_DIR and loaded from there, so
#  startup never touches the network. Everything optional is guarded: a bare
#  machine still gets a working shell.
#
#  ORDERING (breaking these fails silently):
#    1. completion zstyles before znap (it runs compinit).
#    2. fast-syntax-highlighting last of the plugins.
#    3. fzf before atuin, or fzf steals Ctrl-R from atuin.
# ============================================================================

# --- 1. PATH + XDG ----------------------------------------------------------
typeset -U path PATH               # unique path entries: prepends cannot stack
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

if [[ -x /opt/homebrew/bin/brew ]] && [[ ":$PATH:" != *":/opt/homebrew/bin:"* ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

# Homebrew behaviour: no implicit `brew update`, casks into ~/Applications,
# and a Brewfile that `brew bundle` finds from any directory.
export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_CASK_OPTS="--appdir=$HOME/Applications"
export HOMEBREW_BUNDLE_FILE="$HOME/.config/homebrew/Brewfile"

[[ -d $HOME/.local/bin ]]              && path=($HOME/.local/bin $path)
[[ -d $HOME/.krew/bin ]]               && path=($HOME/.krew/bin $path)
# mise shims instead of `mise activate zsh`: no hook-env subprocess per prompt.
[[ -d $HOME/.local/share/mise/shims ]] && path=($HOME/.local/share/mise/shims $path)

export EDITOR=nvim
export VISUAL=nvim
export STARSHIP_CONFIG="$HOME/.config/starship/starship.toml"

# --- 1b. Missing-tool report -------------------------------------------------
# Optional tools register their absence here; one line is printed at the end of
# startup so a bare machine says what is missing instead of silently dropping
# features. ZSH_QUIET=1 hides it.
typeset -ga _zsh_missing
_need() {
  (( $+commands[$1] )) && return 0
  _zsh_missing+=("$1")
  return 1
}

# --- 2. Shell options + history ---------------------------------------------
setopt interactivecomments
zle_highlight=('paste:none')

HISTFILE=~/.zsh_history
HISTSIZE=50000
SAVEHIST=50000
setopt INC_APPEND_HISTORY HIST_REDUCE_BLANKS HIST_IGNORE_SPACE \
       HIST_IGNORE_ALL_DUPS HIST_SAVE_NO_DUPS HIST_VERIFY SHARE_HISTORY

# --- 3. Completion zstyles (before znap) ------------------------------------
[[ -d $XDG_CACHE_HOME/zsh/compcache ]] || mkdir -p $XDG_CACHE_HOME/zsh/compcache
zstyle ':completion:*' use-cache on
zstyle ':completion:*' cache-path $XDG_CACHE_HOME/zsh/compcache
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
zstyle ':completion:*' menu select
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '[%d]'
zstyle ':fzf-tab:*' use-fzf-default-opts yes

# --- 4. znap + plugins -------------------------------------------------------
# znap sits in .../znap/znap and clones plugins next to it, so nothing lands
# directly in ~/.local/share.
: ${ZNAP_DIR:=$XDG_DATA_HOME/znap/znap}
zstyle ':znap: repos-dir' ${ZNAP_DIR:h}

if [[ ! -r $ZNAP_DIR/znap.zsh ]] && (( $+commands[git] )); then
  git clone --depth 1 --quiet https://github.com/marlonrichert/zsh-snap.git \
    $ZNAP_DIR 2>/dev/null
fi

if [[ -r $ZNAP_DIR/znap.zsh ]]; then
  source $ZNAP_DIR/znap.zsh

  znap source zsh-users/zsh-completions
  znap source zsh-users/zsh-autosuggestions
  (( $+commands[fzf] )) && znap source Aloxaf/fzf-tab || _need fzf

  export ZSH_AUTOSUGGEST_USE_ASYNC=1
  export ZSH_AUTOSUGGEST_BUFFER_MAX_SIZE=20
  export ZSH_AUTOSUGGEST_STRATEGY=(history completion)

  # Last: it wraps ZLE widgets, so later plugins would wrap the wrapper.
  znap source zdharma-continuum/fast-syntax-highlighting
else
  # No znap: still give a working completion system.
  autoload -Uz compinit && compinit -C -d $XDG_CACHE_HOME/zsh/compdump 2>/dev/null
fi

# --- 5. Tools (cached with znap eval) ---------------------------------------
# znap eval caches each init output in $XDG_CACHE_HOME/zsh-snap/eval and replays
# the cached file, so startup reads a file instead of running four binaries
# (~26 ms -> ~16 ms measured; the rest is the 24 KB fzf script itself).
#
# Accepted risk: znap never checks the command's exit status. A failing init
# writes an empty cache, returns 0, and is never retried, so the feature just
# vanishes. The cache is also not invalidated when a tool is upgraded.
# Recovery is always the same:
#     rm -rf ~/.cache/zsh-snap/eval
# A tool that is not installed at all is still reported by _need, and is never
# cached (znap eval is not called for it).
_init() {
  _need $1 || return 0
  if (( $+functions[znap] )); then
    znap eval "$1" "$2"
  else
    eval "$2"
  fi
}

# fzf first: `fzf --zsh` binds ^R/^T, and atuin must win ^R afterwards.
if (( $+commands[fzf] )); then
  _init fzf 'fzf --zsh'
  if (( $+commands[fd] )); then
    export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
    export FZF_CTRL_T_COMMAND=$FZF_DEFAULT_COMMAND
    export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'
  fi
fi

_init starship 'starship init zsh --print-full-init'
_init zoxide   'zoxide init zsh'
_init atuin    'atuin init zsh --disable-up-arrow'

# Used by ~/.aliases, not here, but reported from one place.
_need kubecolor || true

# --- 6. Local overrides + aliases -------------------------------------------
[[ -r ~/.zshrc.local ]] && source ~/.zshrc.local
[[ -r ~/.aliases ]]     && source ~/.aliases

# --- 7. Startup report -------------------------------------------------------
_zsh_report() {
  (( ${#_zsh_missing} )) || return 0
  [[ -n ${ZSH_QUIET:-} ]] && return 0
  print -u2 "zsh: missing optional tools: ${(j:, :)_zsh_missing}  (ZSH_QUIET=1 hides this)"
}
_zsh_report
unset _zsh_missing
unfunction _need _init _zsh_report
