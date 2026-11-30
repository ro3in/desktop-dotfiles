#!/usr/bin/env bash
# init-repo.sh: one time only. Creates the private/public GitHub repo and connects this folder to it.
#
#   ./init-repo.sh              uses the default name desktop-dotfiles, private
#   ./init-repo.sh NAME --public
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

NAME="${1:-desktop-dotfiles}"
VIS="--private"
for a in "$@"; do [ "$a" = "--public" ] && VIS="--public"; done
case "$NAME" in --*) NAME="desktop-dotfiles" ;; esac

command -v gh >/dev/null 2>&1 || die "GitHub CLI not found: sudo pacman -S github-cli"
gh auth status >/dev/null 2>&1 || die "run 'gh auth login' first"
USER_NAME="$(gh api user --jq .login)"

if [ -d "$REPO/.git" ]; then
  say "already a git repo: $(git -C "$REPO" remote get-url origin 2>/dev/null || echo 'no remote')"
else
  git -C "$REPO" init -q
  git -C "$REPO" add -A
  git -C "$REPO" commit -q -m "desktop snapshot: first import"
fi

if git -C "$REPO" remote get-url origin >/dev/null 2>&1; then
  say "remote already set: $(git -C "$REPO" remote get-url origin)"
else
  gh repo create "$USER_NAME/$NAME" $VIS --source "$REPO" --remote origin --push \
    || die "gh repo create failed"
  say "created $USER_NAME/$NAME"
fi

# the secret scan runs on every commit, including ones you make by hand
HOOK="$REPO/.git/hooks/pre-commit"
printf '#!/usr/bin/env bash\nexec python3 "%s/lib/scan-secrets.py" --staged\n' "$REPO" > "$HOOK"
chmod +x "$HOOK"
say "pre-commit secret scan installed"
