#!/usr/bin/env bash
# restore.sh: put this snapshot back on a machine.
#
#   ./restore.sh                  preview: what would change, nothing is written
#   ./restore.sh --yes            write the files (backs up what it replaces)
#   ./restore.sh --yes --packages install the packages too (slow, needs sudo)
#
# It only ever ADDS and replaces files: nothing in $HOME is deleted, so binaries the
# snapshot does not carry (AppImages, node, uv) stay where they are.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
command -v rsync >/dev/null 2>&1 || die "rsync is needed: sudo pacman -S rsync"

GO=0; PKGS=0
for a in "$@"; do
  case "$a" in
    --yes|-y)   GO=1 ;;
    --packages) PKGS=1 ;;
    -h|--help)  sed -n '2,11p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) die "unknown option: $a" ;;
  esac
done

FILTER="$(filter_file)"
trap 'rm -f "$FILTER"' EXIT
BK="$HOME_DIR/.config-backup-$(date +%Y%m%d-%H%M%S)"

# overlay copy: no --delete, so files only this machine has are left alone
R=(rsync -a --no-links --no-owner --no-group --filter="merge $FILTER")
RG=("${R[@]}" --dry-run --itemize-changes)

[ -f "$REPO/state/last-sync.txt" ] && say "snapshot: $(head -1 "$REPO/state/last-sync.txt")"
[ "$GO" = 1 ] || warn "this is a preview — add --yes to write anything"
[ "$PKGS" = 1 ] || warn "packages are not installed (add --packages for that)"

changed=0
while IFS= read -r p; do
  src="$REPO/$p"; dst="$(to_home "$p")"
  [ -e "$src" ] || continue

  if [ -d "$src" ]; then
    n="$("${RG[@]}" "$src/" "$dst/" 2>/dev/null | wc -l)"
    [ "$n" -gt 0 ] || continue
    changed=$((changed + 1))
    if [ "$GO" = 1 ]; then
      if [ -e "$dst" ]; then
        mkdir -p "$BK/$(dirname "${dst#"$HOME_DIR"/}")"
        cp -a "$dst" "$BK/${dst#"$HOME_DIR"/}" 2>/dev/null || true
      fi
      mkdir -p "$dst"
      "${R[@]}" "$src/" "$dst/" || warn "rsync failed for $p"
      say "  restored $p"
    else
      printf '  would restore %-30s -> %s  (%s file(s))\n' "$p" "$dst" "$n"
    fi
  else
    if [ -e "$dst" ] && cmp -s "$src" "$dst"; then continue; fi
    changed=$((changed + 1))
    if [ "$GO" = 1 ]; then
      if [ -e "$dst" ]; then
        mkdir -p "$BK/$(dirname "${dst#"$HOME_DIR"/}")"
        cp -a "$dst" "$BK/${dst#"$HOME_DIR"/}" 2>/dev/null || true
      fi
      mkdir -p "$(dirname "$dst")"
      cp -f "$src" "$dst"
      say "  restored $p"
    else
      printf '  would restore %-30s -> %s\n' "$p" "$dst"
    fi
  fi
done < <(list_paths)

# ---- systemd --user units that came with the snapshot ----
UNITS="$REPO/config/systemd/user"
if [ -d "$UNITS" ]; then
  for u in "$UNITS"/*.service "$UNITS"/*.timer; do
    [ -e "$u" ] || continue
    name="$(basename "$u")"
    if [ "$GO" = 1 ]; then
      systemctl --user daemon-reload >/dev/null 2>&1 || true
      systemctl --user enable --now "$name" >/dev/null 2>&1 \
        && say "  enabled $name" || warn "  could not enable $name"
    else
      printf '  would enable %s\n' "$name"
    fi
  done
fi

if [ "$GO" != 1 ]; then
  printf '\n%s\n' "$changed path(s) differ. Re-run with --yes to write them."
  exit 0
fi

# ---- packages, if asked ----
if [ "$PKGS" = 1 ]; then
  say "installing packages"
  bash "$REPO/install-packages.sh" || warn "install-packages.sh reported a problem"
fi

# git keeps "is executable" but not group/other read: put 755 back on the scripts
if [ -d "$HOME_DIR/.local/bin" ]; then
  bash "$REPO/lib/apply-permissions.sh" "$HOME_DIR/.local/bin"
fi

# the GPU recorder patch lives outside the shell's repo on purpose: put it back
REAPPLY="$HOME_DIR/.config/rice/gpu-recorder/reapply.py"
if [ -f "$REAPPLY" ]; then
  if [ -f "$HOME_DIR/shadows-shell/bin/rice-hotcorner" ]; then
    say "re-applying the GPU recorder patch"
    python3 "$REAPPLY" || warn "reapply.py reported a problem (run: rice-gpu-recorder --check)"
  else
    warn "the shell is not installed yet: after ./install.sh in ~/shadows-shell, run rice-gpu-recorder"
  fi
fi

[ -d "$BK" ] && say "the files it replaced are in $BK"
say "done — log out and back in."
