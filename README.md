# Desktop backup

A snapshot of my CachyOS + Hyprland desktop: shell and app configs, my own scripts,
and the package lists needed to rebuild it. No binaries, no app data, no secrets.

Made for the [DarkShadowShell](https://github.com/shadowww-dev/DarkShadowShell) rice, but it
is just a config snapshot — it works with any Arch-based setup.

## What is in here

| Path | What it is |
|---|---|
| `config/` | `~/.config/*` — hypr, quickshell, rice, waybar, swaync, kitty, fish, nvim, btop, … |
| `local/bin/` | `~/.local/bin` — my shell scripts (`rice-*`, `hypr-set`, …) |
| `local/share/rice`, `local/share/applications` | the shell's shared data and the `.desktop` files |
| `home/` | `.bashrc`, `.bash_profile`, `.gitconfig`, `.face` |
| `packages/` | explicit pacman packages, AUR packages, npm globals, flatpaks |
| `paths.conf` | the list of what is copied — the single place to add or remove something |
| `lib/excludes.txt` | what is never copied, and why |

`state/` holds the shell version and the date of the last sync.

## Getting a snapshot

```bash
cd ~/desktop-backup
./sync.sh              # copy, scan for secrets, commit
./sync.sh --dry-run    # see what would change first
git push               # send it to GitHub
```

`sync.sh` never deletes anything from `$HOME` — files removed from the desktop just disappear
from the repo. Binaries (AppImages, `uv`, …) and secrets are skipped automatically.

## Restoring it

On a fresh install of the shell:

```bash
git clone https://github.com/ro3in/desktop-dotfiles ~/desktop-backup
cd ~/desktop-backup
./restore.sh                        # preview: what would change
./restore.sh --yes --overwrite      # write the files
./restore.sh --yes --overwrite --packages   # …and install every package
```

Then log out and back in. `restore.sh` backs up whatever it replaces to
`~/.config-backup-<timestamp>/`, enables the systemd `--user` units from the snapshot, and
re-applies the GPU recorder patch (`~/.config/rice/gpu-recorder/reapply.py`).

## Keeping it current

The snapshot does not update itself. Run `./sync.sh && git push` whenever something worth
keeping changes — weekly is plenty, and after any shell update.

There is also `backup-now.sh`, which does sync + commit + push quietly and is what a timer
would call:

```bash
systemctl --user link ~/desktop-backup/systemd/desktop-backup.timer
```

## Adding something new

Add its path to `paths.conf`, then `./sync.sh`. Directories that contain secrets go in
`lib/excludes.txt` instead — every commit runs `lib/scan-secrets.py` and refuses to save
anything that looks like a key.

## Scripts

| Script | Does |
|---|---|
| `./sync.sh` | copy `$HOME` → this repo, scan for secrets, commit (`--dry-run`, `--no-commit`) |
| `./restore.sh` | preview a restore; `--yes` writes it, `--yes --packages` installs packages too |
| `./install-packages.sh` | only the packages (`--dry-run` supported) |
| `./doctor.sh` | check that every path in `paths.conf` is present and no secret slipped in |
| `./init-repo.sh` | one time: create the GitHub repo and the pre-commit hook |
| `./backup-now.sh` | silent sync + commit + push, for the timer |

## Restoring, step by step

```bash
# 1. fresh DarkShadowShell install (if you want the shell at all)
git clone https://github.com/shadowww-dev/DarkShadowShell ~/shadows-shell
cd ~/shadows-shell && ./install.sh

# 2. this snapshot on top
git clone https://github.com/ro3in/desktop-dotfiles ~/desktop-backup
cd ~/desktop-backup
./restore.sh --yes --packages

# 3. log out, log back in
```

`restore.sh` only adds and replaces files — it never deletes anything from `$HOME`, so
binaries that this repo does not carry are left in place.
