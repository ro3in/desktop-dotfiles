#!/usr/bin/env bash
# sync.sh: copy the current state of your desktop into this repo.
#
#   ./sync.sh                 copy, show what changed, and commit
#   ./sync.sh --dry-run       show what would change, change nothing
#   ./sync.sh --no-commit     copy the files, do not commit
#
# Run it whenever you want a snapshot (weekly is plenty). It never deletes anything from
# $HOME: files removed here only disappear from the repo.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
command -v rsync >/dev/null 2>&1 || die "rsync is needed: sudo pacman -S rsync"

DRY=0; COMMIT=1
for a in "$@"; do
  case "$a" in
    --dry-run)   DRY=1 ;;
    --no-commit) COMMIT=0 ;;
    -h|--help)   sed -n '2,12p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) die "unknown option: $a" ;;
  esac
done

FILTER="$(filter_file)"
trap 'rm -f "$FILTER"' EXIT
RS=(rsync "${RSYNC_OPTS[@]}" --filter="merge $FILTER")
[ "$DRY" = 1 ] && RS+=(--dry-run --itemize-changes)

say "copying $HOME_DIR into $REPO"
while IFS= read -r p; do
  src="$(to_home "$p")"
  dst="$REPO/$p"
  if [ ! -e "$src" ]; then
    # removed from the machine: drop it from the repo too
    if [ -e "$dst" ]; then
      say "  gone from here: $p"
      [ "$DRY" = 1 ] || rm -rf "$dst"
    fi
    continue
  fi
  if [ -d "$src" ]; then
    mkdir -p "$dst"
    "${RS[@]}" "$src/" "$dst/" || warn "rsync failed for $p"
  else
    mkdir -p "$(dirname "$dst")"
    "${RS[@]}" "$src" "$(dirname "$dst")/" || warn "rsync failed for $p"
  fi
done < <(list_paths)

# package lists are generated, not copied
if [ "$DRY" = 1 ]; then
  bash "$REPO/lib/write-packages.sh" --dry-run >/dev/null 2>&1 || true
else
  bash "$REPO/lib/write-packages.sh" || warn "package list failed"
fi

# the shell version, so a snapshot says what it was taken against
if [ -f "$HOME_DIR/.config/rice/version" ]; then
  cp -f "$HOME_DIR/.config/rice/version" "$REPO/state/shell-version" 2>/dev/null || true
elif [ -f "$HOME_DIR/shadows-shell/VERSION" ]; then
  cp -f "$HOME_DIR/shadows-shell/VERSION" "$REPO/state/shell-version" 2>/dev/null || true
fi
mkdir -p "$REPO/state"
{ printf 'synced %s\n' "$(date -Iseconds)"; uname -sr; } > "$REPO/state/last-sync.txt"

# ---- secrets ----
say "scanning for secrets"
if ! python3 "$REPO/lib/scan-secrets.py" \
      $(list_paths | while read -r p; do find "$REPO/$p" -type f 2>/dev/null; done) >/dev/null 2>"$REPO/.scan.out"; then
  cat "$REPO/.scan.out" >&2
  rm -f "$REPO/.scan.out"
  die "nothing was committed (see above). Fix the files, then run ./sync.sh again."
fi
rm -f "$REPO/.scan.out"

# ---- commit ----
if [ "$DRY" = 1 ]; then
  say "dry run: nothing written"
  git -C "$REPO" status --short 2>/dev/null | head -40
  exit 0
fi
[ "$COMMIT" = 1 ] || { say "copied, not committed"; exit 0; }
[ -d "$REPO/.git" ] || die "this folder is not a git repo yet: run ./init-repo.sh"

cd "$REPO" || die "cannot enter $REPO"
git add -A || die "git add failed"
if git diff --cached --quiet; then
  say "no changes since the last snapshot"
  exit 0
fi
ver="$(cat state/shell-version 2>/dev/null | tr -d '\n')"
msg="sync: desktop snapshot${ver:+ (shell V$ver)}  $(date '+%Y-%m-%d %H:%M')"
git commit -q -m "$msg" || die "commit failed"
say "committed: $msg"
git --no-pager log --oneline -1
printf '\n%s\n' "Push it with:  git -C $REPO push"
