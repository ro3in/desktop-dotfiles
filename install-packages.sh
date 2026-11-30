#!/usr/bin/env bash
# install-packages.sh: put the packages from packages/ back on a fresh install.
#
#   ./install-packages.sh            install everything
#   ./install-packages.sh --dry-run  only print what it would do
#
# Repo packages need pacman (Arch/CachyOS). AUR packages need yay or paru; if neither is
# installed, this builds yay from the AUR.
set -uo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1
PKG="$REPO/packages"

run() {
  if [ "$DRY" = 1 ]; then printf '  would run: %s\n' "$*"; else "$@"; fi
}

command -v pacman >/dev/null 2>&1 || die "this script is for Arch-based systems (no pacman found)"

if [ -f "$PKG/OS.txt" ]; then
  say "lists were written on: $(tail -1 "$PKG/OS.txt" | sed 's/^# written [^ ]* on //')"
fi

# ---- repo packages ----
if [ -s "$PKG/pacman-explicit.txt" ]; then
  say "repo packages ($(wc -l < "$PKG/pacman-explicit.txt"))"
  if [ "$DRY" = 1 ]; then
    cat "$PKG/pacman-explicit.txt" | sed 's/^/  /'
  else
    sudo pacman -S --needed --noconfirm - < "$PKG/pacman-explicit.txt" || warn "some repo packages failed"
  fi
fi

# ---- AUR ----
if [ -s "$PKG/pacman-aur.txt" ]; then
  say "AUR packages ($(wc -l < "$PKG/pacman-aur.txt"))"
  HELPER="$(command -v yay || command -v paru || true)"
  if [ -z "$HELPER" ]; then
    warn "no yay/paru: building yay first"
    if [ "$DRY" = 1 ]; then
      echo "  would clone https://aur.archlinux.org/yay.git and makepkg -si"
    else
      command -v git >/dev/null || sudo pacman -S --needed --noconfirm git base-devel
      tmp="$(mktemp -d)"; git clone --depth=1 https://aur.archlinux.org/yay.git "$tmp/yay" \
        && ( cd "$tmp/yay" && makepkg -si --noconfirm ) || die "could not build yay"
      HELPER="$(command -v yay)"
    fi
  fi
  case "$HELPER" in
    */yay)  run yay -S --needed --noconfirm - < "$PKG/pacman-aur.txt" ;;
    */paru) run paru -S --needed --noconfirm - < "$PKG/pacman-aur.txt" ;;
  esac
fi

# ---- flatpak ----
if [ -s "$PKG/flatpak.txt" ]; then
  if command -v flatpak >/dev/null 2>&1; then
    say "flatpaks ($(wc -l < "$PKG/flatpak.txt"))"
    while IFS= read -r app; do
      [ -n "$app" ] && run flatpak install -y flathub "$app"
    done < "$PKG/flatpak.txt"
  else
    warn "flatpak not installed: skipping packages/flatpak.txt"
  fi
fi

# ---- npm ----
if [ -s "$PKG/npm-global.txt" ]; then
  if command -v npm >/dev/null 2>&1; then
    say "npm global ($(wc -l < "$PKG/npm-global.txt"))"
    run xargs -r npm install -g < "$PKG/npm-global.txt"
  else
    warn "npm not installed: skipping packages/npm-global.txt"
  fi
fi

# ---- pipx ----
if [ -s "$PKG/pipx.txt" ] && command -v pipx >/dev/null 2>&1; then
  say "pipx ($(wc -l < "$PKG/pipx.txt"))"
  run xargs -r pipx install < "$PKG/pipx.txt"
fi

say "done"
