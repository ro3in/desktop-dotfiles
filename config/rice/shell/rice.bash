# DarkShadow's Shell (Settings > Desktop > Look & Feel). This file is written again by the shell: your own
# settings go in your ~/.bashrc, after the line that loads this one.
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac
case $- in *i*) ;; *) return ;; esac
HISTSIZE=10000; HISTCONTROL=ignoredups:erasedups
shopt -s histappend autocd 2>/dev/null
bind 'set completion-ignore-case on' 2>/dev/null
# the same prompt as fish: a folder, where you are, >
PS1='\[\e[35m\]󰉋\[\e[0m\] \w> '

if [ -e "/home/robin/.config/rice/fetch-on-open" ] && [ "$TERM_PROGRAM" != vscode ] && command -v fastfetch >/dev/null 2>&1; then
  fastfetch
fi
