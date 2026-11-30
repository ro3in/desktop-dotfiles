#!/usr/bin/env bash
# Shared bits for sync.sh and restore.sh. Nothing here touches your files by itself.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PATHS="$REPO/paths.conf"
EXCLUDES="$REPO/lib/excludes.txt"
HOME_DIR="${HOME}"

# path in the repo -> path in $HOME, and back again
to_home() { # to_home config/hypr  =>  /home/you/.config/hypr
  local p="$1"
  case "$p" in
    config/*) echo "$HOME_DIR/.${p}" ;;      # .config/...
    local/*)  echo "$HOME_DIR/.${p}" ;;      # .local/...
    home/*)   echo "$HOME_DIR/${p#home/}" ;;
    *)        echo "$HOME_DIR/$p" ;;
  esac
}

# every line of paths.conf that is not blank or a comment
list_paths() {
  local p
  while IFS= read -r p; do
    case "$p" in ''|'#'*) continue ;; esac
    printf '%s\n' "$p"
  done < "$PATHS"
}

# the rsync filter file: excludes.txt with each pattern turned into an exclude rule
# (a "merge" file wants rules like "- pattern"; excludes.txt stays readable with plain patterns)
# A leading "!" in excludes.txt means include (+ rule).
filter_file() {
  local f line
  f="$(mktemp "${TMPDIR:-/tmp}/desktop-backup-filters-XXXXXX")"
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in
      '!'*) printf '+ %s\n' "${line#!}" >> "$f" ;;
      *)    printf -- '- %s\n' "$line" >> "$f" ;;
    esac
  done < "$EXCLUDES"
  echo "$f"
}

# rsync that: keeps everything in the repo, removes what is gone from $HOME, never follows links out of $HOME,
# never copies a symlink (so no absolute /home/robin paths to break on a new machine)
RSYNC_OPTS=(-a --delete --delete-excluded --no-links --safe-links --no-owner --no-group)

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }
