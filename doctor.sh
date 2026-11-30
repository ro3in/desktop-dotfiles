#!/usr/bin/env bash
# doctor.sh: check that this snapshot is complete and safe to publish.
#
#   ./doctor.sh
#
# Prints a PASS/FAIL line per path in paths.conf. Run it after ./sync.sh if you have
# added something new, or before you make the repo public.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

fail=0
printf '%-34s %-8s %s\n' "PATH" "STATUS" "NOTE"
printf '%s\n' "----------------------------------------------------------------------"
while IFS= read -r p; do
  src="$(to_home "$p")"
  dst="$REPO/$p"
  if [ ! -e "$src" ]; then
    printf '%-34s %-8s %s\n' "$p" "skip" "not on this machine"
    continue
  fi
  if [ ! -e "$dst" ]; then
    printf '%-34s %-8s %s\n' "$p" "MISSING" "in \$HOME but not in the repo — run ./sync.sh"
    fail=$((fail + 1))
    continue
  fi
  if [ -d "$src" ]; then
    n="$(find "$dst" -type f | wc -l)"
  else
    n=1
  fi
  printf '%-34s %-8s %s\n' "$p" "ok" "$n file(s)"
done < <(list_paths)

printf '\n'
printf '%-34s %-8s %s\n' "packages" "$([ -s "$REPO/packages/pacman-explicit.txt" ] && echo ok || echo MISSING)" \
  "$(wc -l < "$REPO/packages/pacman-explicit.txt" 2>/dev/null || echo 0) explicit, $(wc -l < "$REPO/packages/pacman-aur.txt" 2>/dev/null || echo 0) AUR"

printf '\n%s\n' "secrets:"
if python3 "$REPO/lib/scan-secrets.py" $(find "$REPO" -path "$REPO/.git" -prune -o -type f -print) >/dev/null 2>"$REPO/.doctor.tmp"; then
  printf '  %-34s ok\n' "scan"
else
  sed 's/^/  /' "$REPO/.doctor.tmp"
  fail=$((fail + 1))
fi
rm -f "$REPO/.doctor.tmp"

printf '\n%s\n' "excluded on purpose:"
for p in config/opencode config/rice/clipboard.json local/bin/uv; do
  [ -e "$REPO/$p" ] && printf '  %-34s PRESENT (should not be!)\n' "$p" && fail=$((fail + 1)) || printf '  %-34s absent\n' "$p"
done

printf '\n'
if [ "$fail" = 0 ]; then
  say "all good"
else
  warn "$fail problem(s) above"
  exit 1
fi
