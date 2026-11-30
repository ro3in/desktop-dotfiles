# DarkShadow's Shell (Settings > Desktop > Look & Feel). This file is written again by the shell: your own
# settings go in your ~/.zshrc, after the line that loads this one.
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
case $- in *i*) ;; *) return ;; esac
HISTFILE="$HOME/.zsh_history"; HISTSIZE=10000; SAVEHIST=10000
setopt share_history hist_ignore_dups auto_cd interactive_comments
bindkey -e
autoload -Uz compinit && compinit -d "${XDG_CACHE_HOME:-$HOME/.cache}/zcompdump"
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
# the same prompt as fish: a folder, where you are, >
PROMPT='%F{magenta}󰉋%f %~> '

if [ -e "/home/robin/.config/rice/fetch-on-open" ] && [ "$TERM_PROGRAM" != vscode ] && command -v fastfetch >/dev/null 2>&1; then
  fastfetch
fi
