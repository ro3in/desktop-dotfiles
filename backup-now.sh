#!/usr/bin/env bash
# backup-now.sh: what sync.sh does, but quiet — for a systemd timer or a cron job.
# Copies, commits and pushes. Nothing is printed unless something went wrong.
set -uo pipefail
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
"$D/sync.sh" >/tmp/desktop-backup.log 2>&1 || { notify-send -u critical "Desktop backup failed" "$(tail -5 /tmp/desktop-backup.log)"; exit 1; }
if [ -d "$D/.git" ] && git -C "$D" remote get-url origin >/dev/null 2>&1; then
  git -C "$D" push -q >>/tmp/desktop-backup.log 2>&1 \
    || notify-send -u critical "Desktop backup: push failed" "$(tail -5 /tmp/desktop-backup.log)"
fi
exit 0
