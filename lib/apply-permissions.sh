#!/usr/bin/env bash
# apply-permissions.sh: put the execute bits back on the scripts in local/bin.
#
# git stores "executable" but not "readable by group/other", so a clone can come back with
# scripts that are 700 and a Hyprland that cannot run them. This fixes the modes after a restore.
set -uo pipefail
BIN="${1:-$HOME/.local/bin}"
[ -d "$BIN" ] || exit 0
n=0
while IFS= read -r -d '' f; do
  head -c 2 "$f" 2>/dev/null | grep -q '#!' || continue
  chmod 755 "$f" && n=$((n + 1))
done < <(find "$BIN" -maxdepth 1 -type f -print0)
printf 'made %s script(s) in %s executable (755)\n' "$n" "$BIN"
