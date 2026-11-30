#!/usr/bin/env bash
# write-packages.sh: write the four package lists from what is installed right now.
# Called by sync.sh. Nothing is installed or removed.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

PKG="$REPO/packages"
mkdir -p "$PKG"

say "package lists"

if command -v pacman >/dev/null 2>&1; then
  # explicitly installed repo packages: the ones you asked for, not the 900 dependencies
  pacman -Qqe 2>/dev/null | sort > "$PKG/pacman-explicit.txt"
  # foreign packages (AUR / local builds)
  pacman -Qqm 2>/dev/null | sort > "$PKG/pacman-aur.txt"
  printf '  pacman: %s explicit, %s AUR\n' \
    "$(wc -l < "$PKG/pacman-explicit.txt")" "$(wc -l < "$PKG/pacman-aur.txt")"
else
  warn "no pacman here: package lists left alone"
fi

if command -v flatpak >/dev/null 2>&1; then
  flatpak list --app --columns=application 2>/dev/null | sort > "$PKG/flatpak.txt"
  printf '  flatpak: %s\n' "$(wc -l < "$PKG/flatpak.txt")"
fi

if command -v npm >/dev/null 2>&1; then
  # npm ls -g --parseable prints one line per global package (just the root when there are none)
  npm ls -g --depth=0 --parseable --global 2>/dev/null \
    | grep -E '/node_modules/' \
    | sed 's|.*/node_modules/||' \
    | grep -vE '^(npm|corepack)$' \
    | sort > "$PKG/npm-global.txt"
  printf '  npm: %s\n' "$(wc -l < "$PKG/npm-global.txt")"
fi

if command -v pipx >/dev/null 2>&1; then
  pipx list --short 2>/dev/null | awk '{print $1}' | sort > "$PKG/pipx.txt"
  printf '  pipx: %s\n' "$(wc -l < "$PKG/pipx.txt")"
fi

# a note the restore side reads, so a CachyOS list is not fed to a Debian box
{
  printf '# written %s on ' "$(date -Iseconds)"
  . /etc/os-release 2>/dev/null && printf '%s %s\n' "${NAME:-?}" "${VERSION_ID:-}"
} > "$PKG/OS.txt"
