# dotfiles

My Arch Linux desktop: a patched [dwl](https://codeberg.org/dwl/dwl) (dwm for Wayland) with a Quickshell bar I wrote for it, fifteen themes that change the whole desktop while it runs, a lock screen, a login screen, and a set of small desktop tools.

These are personal configs. Monitor names (`DP-1`, `DP-3`), paths and app choices fit my machine, so read before you copy.

![Kor theme](docs/screenshots/kor-scenefx.png)

More screenshots are in [`docs/screenshots/`](docs/screenshots).

## What is in here

| Path | What it holds |
|---|---|
| `dwl/` | The compositor: dwl v0.9 as a git subtree, with the ipc, monitorconfig, autostart, animation and scenefx patches and my own additions. `config.h` holds the window management keys; app keys are in `keys.conf`, window rules in `rules.conf` |
| `bar/` | The Quickshell bar: three layouts (strip, islands, rail), tray, panels, notifications centre, lock screen, static wallpaper with a drawn-in transition (`WallFx.qml` + shader), and a small C client for dwl's IPC |
| `themes/` | One JSON file per theme: window manager, bar, terminal, menu, notifications, cursor, wallpapers |
| `bin/dwl-*` | Session wrapper, autostart, theme switcher, key sheet, screenshot, clipboard, download |
| `bin/dot-*` | Tools that do not depend on the session (Drive, send to phone, downloads, file-manager actions, OCR…) |
| `sddm/` | Login screen theme that follows the active theme |
| `portal/` | xdg-desktop-portal settings for screen sharing |
| `config/` | App configs symlinked into `~/.config` by `dot-link` (Alacritty, btop, fastfetch, Neovim, Starship, environment.d) |
| `templates/` | Colour templates for Vesktop and Telegram, filled by `dwl-theme` |
| `wallpapers/omarchy/` | Backgrounds from Omarchy, used as static wallpapers |
| `extras/` | Pieces installed by hand: Dolphin service menus and the same actions as Luciole scripts (`extras/luciole/`, filtered by file type in `run`), systemd user units, `.desktop` launchers, MIME defaults, Firefox Nord theme, `browser-theme` (extension that gives web pages the theme colours as CSS variables) |
| `install/` | `arch/install.sh` bootstraps a fresh Arch install; `dwl.sh` builds and installs the desktop |
| `tests/` | Unit tests for the tools and a headless test that applies every theme |
| `docs/dwl.md` | The details and the traps (in Turkish) |

## How it fits together

SDDM starts `bin/dwl-session`. It pins wlroots to the right GPU, sets the environment (including `DWL_HOME`, the root of this repo) and runs dwl. dwl starts `bin/dwl-autostart`, which launches the bar, the notification daemon, the polkit agent and the clipboard watcher. Nothing in the installed binary points at the repo: shortcuts and autostart go through `$DWL_HOME`.

`dwl-theme apply <id>` renders one theme JSON into `~/.local/state/dwl-theme/`. dwl watches `dwl.conf` there (colours, border, gaps, animation, corner radius, shadow, blur, cursor) and the bar watches `theme.json`, so both change without a restart. The same command recolours Alacritty, fuzzel, dunst, Qt/KDE/GTK apps, Obsidian, Vesktop, Spotify (spicetify), Pear Desktop / YouTube Music (live over a 127.0.0.1 DevTools port), Telegram, Luciole (`~/.config/luciole/colors.toml`, reloaded live) and the login screen.

## Install

```bash
git clone https://github.com/savpavi/dotfiles ~/dotfiles
~/dotfiles/install/dwl.sh --dry-run   # see what it would do
~/dotfiles/install/dwl.sh             # packages, build, install, login screen, user links, checks
```

On a fresh Arch install, `install/arch/install.sh` does the whole machine (packages, AUR, Flatpaks, config links, services) and runs `dwl.sh` as one of its stages.

App, tool and media keys live in `dwl/keys.conf` (`super+e = luciole`, `super+b = [app id] command` to focus an open window instead of starting another; ` ## label` shows in `dwl-keys`). dwl reloads it when it is saved, so no rebuild is needed. Machine-local additions and overrides go in `~/.config/dwl/keys.conf`, read after the repo file. Window management keys stay in `dwl/config.h`.

Window rules live in `dwl/rules.conf` (`rule = telegram tag=2 mon=DP-3 tile`), together with `attach` (whether a new window takes the master area or goes to the bottom of the stack), `mfact` and `nmaster`. It is reloaded on save like `keys.conf`; rules apply to windows opened after that. `tile` keeps an app tiled even when it reports a fixed size, while its dialogs still float. Machine-local additions go in `~/.config/dwl/rules.conf`.

After changing `dwl/dwl.c` or `dwl/config.h`: `install/dwl.sh derle kur` (no password: it installs to `~/.local/bin/dwl`, which `dwl-session` prefers), then log out and in. The bar, the themes and the scripts need no install; the bar reloads when a file is saved.

## Themes

```bash
dwl-theme list            # themes, active one marked
dwl-theme apply kor       # apply one
dwl-theme pick            # choose in fuzzel (Super+Ctrl+Shift+Space)
dwl-theme wall next       # next wallpaper of the active theme
dwl-theme check           # validate the theme files
```

Mürekkep, Kor, Fener, Evangelion, Bakır, Kar, Neon, Yosun, Nord, Catppuccin, Rosé Pine, Monokrom, Vesper, Cobalt2, Matcha. A new theme is a copy of one JSON with other colours. `live` lists Wallpaper Engine Workshop ids played through waywallen; static wallpapers per theme live outside the repo in `~/.config/dwl-theme/walls.json`.

## Tests

```bash
python3 -m unittest discover -s tests   # the dot-* tools
tests/themes.sh                         # every theme in a headless dwl session
```

`tests/themes.sh` validates the theme files, starts dwl without a screen and with a temporary state directory, applies each theme, switches the wallpaper, and fails if dwl or the bar dies or the bar logs a QML error. It does not touch the running session and it does not look at pixels.

## Desktop tools

| Command | Does |
|---|---|
| `dwl-grab` / `dot-grab` | Download the focused browser tab or the clipboard link: video sites via yt-dlp, galleries via gallery-dl, otherwise the direct file links on the page |
| `dot-dlcheck [--days N] [--recent H] [--source ext\|browser\|all] [--no-hash]` | Report-only download check: from the Helium download history, files fetched twice (same URL or same name, including userscript downloads), cancelled ones and a per-folder summary of the last H hours (default 24); a second per-folder summary of files that reached the disk in those hours from any source, so downloads the history never saw (other tools, private windows) show up too; in `~/Downloads`, leftover `.part`/`.crdownload` files and byte-identical copies (size, then a sampled hash, then a full hash; hashes are cached). Deletes nothing |
| `dwl-shot region\|edit\|screen` | Screenshot with grim/slurp, optionally edited in satty |
| `dwl-clip` | Clipboard history (cliphist) in fuzzel |
| `dwl-keys` | Key sheet generated from `dwl/config.h` (Super+K) |
| `dot-drive` | Google Drive through an rclone mount: status for the bar, share links, folder sync |
| `dot-update [check\|status\|list\|run\|open]` | Arch update check for the bar: `checkupdates` plus AUR updates (paru or yay), matched against a community list of known-malicious AUR packages (refreshed daily, fail-closed). A listed package stops `run`; AUR packages are flagged for a PKGBUILD review; `run` asks before the pacman upgrade and the AUR helper. Adapted from [quickshell-dots](https://github.com/HANCORE-linux/quickshell-dots) (MIT) |
| `dot-replay [toggle\|save\|start\|stop\|status]` | "Save the last 30 seconds" with gpu-screen-recorder's replay buffer (hardware encoding, focused monitor, desktop audio). Off until toggled (Ctrl+Shift+Print); Ctrl+Print saves to `~/Videos/Replay`. Seconds, fps, folder, monitor and audio are set in `~/.config/dot-replay/env` |
| `dot-send [FILE…]` | Send files to the paired phone over KDE Connect; LocalSend for other devices |
| `dot-wallfx <pick\|map\|warm\|install>` | Maps for the wallpaper transition: `sketch` draws the subject's outline with a pen and lets the rest bleed out, `spread` bleeds in from a few points. `install` sets up the cut-out (rembg in its own venv, about 900 MB) |
| `dot-fm` | Actions behind the Dolphin service menus and Luciole scripts: video and PDF tools, copy path, rename, duplicates |
| `dot-rgb [RRGGBB\|off]` | Paint RAM, mouse, board and ARGB headers (OpenRGB) plus the Logitech mouse/headset (Solaar) and the Epomaker HE75 Mag one colour; no argument = the dwl theme accent, which `dwl-theme apply` also sets |
| `dot-lcd [FILE]` | Picture on the Thermalright cooler LCD (trcc-linux): no argument = the dwl theme's current static wallpaper cropped to the panel, or a per-theme file from `~/.config/dwl-theme/lcd.json`; GIFs are turned into MP4. `dwl-theme apply` calls it too |
| `dot-panel [open]` | Desk panel for an old Android phone over USB (`adb reverse`, listens on 127.0.0.1 only): clock, Claude usage from the bar's cache, CPU/GPU/RAM, now playing, volume, storage health (disk use, NVMe temperature, smartd warnings, optional Tailscale NAS ping), a mic/camera-in-use light, theme picker and paged buttons in the dwl theme colours. Buttons run a fixed table of commands, extended in `~/.config/dot-panel/actions.json`; `open` shows it on the phone |
| `dot-ocr` | Select a region, copy its text (tesseract) |
| `dot-yakala [TEXT…\|--clipboard]` | Quick capture into a notes inbox (Super+I): type a note, or press Enter on an empty line to take the clipboard; a link becomes a reference note with the page title. The folder is machine-local (`DOT_YAKALA_DIR` or `~/.config/dot-yakala/dir`); clipboard content marked by a password manager or shaped like a secret is refused |
| `dot-webapp Name https://url` | Create a Helium web-app launcher (never overwrites) |
| `dot-resolve [FILE…]` | Prepare a video for DaVinci Resolve |
| `dot-quicklook FILE` | Quick Look-style preview through GNOME Sushi |
| `dot-spin` | Spinning ASCII Arch logo next to fastfetch |
| `dot-link` | Symlink `config/*` into `~/.config`, backing up what is there |
| `dot-askpass` | Zenity askpass helper for `sudo -A` |

`dot-send` needs `kdeconnect` and `zenity`. `dot-update` needs `pacman-contrib`, `jq` and `curl`; `dot-replay` needs `gpu-screen-recorder`; the bar's now-playing waveform uses `cava` when it is installed. `dot-drive` needs `rclone` with a remote named `gdrive:`; the units are in `extras/systemd/`. `dot-grab` needs `yt-dlp[default]` and `gallery-dl`, e.g. via `uv tool install`. `dot-wallfx` needs `python-numpy`, `python-pillow` and, for `install`, `uv`; rebuilding the shader needs `qsb` from `qt6-shadertools`. `dot-rgb` needs `openrgb` and the `openrgb-server.service` user unit from `extras/systemd/` (on an ASUS Aura board it sizes the three ARGB headers itself on every run, `DOT_RGB_ARGB_LEDS` LEDs each, default 120; `DOT_RGB_AURA` picks the device); the keyboard step uses `iot_driver` from [monsgeek-akko-linux](https://github.com/echtzeit-solutions/monsgeek-akko-linux) in `~/.local/bin` with a local `set-led --invert-dazzle` flag (this firmware reads the dazzle byte the other way round: 8 = rainbow, 7 = solid) and a `uaccess` udev rule for `3151:502b` (2.4G) / `502f` (cable). `dot-panel` needs `adb`, `playerctl` and `wpctl`; the unit is `extras/systemd/dot-panel.service`, on the phone either "Install app" in Chrome, or the full-screen app from `panel/android/build.sh` (Java, no Gradle; needs a JDK, Android build-tools and one platform), set as the home app. `dot-lcd` needs `trcc-linux` (`pipx install trcc-linux`), `ffmpeg`, the `trcc-daemon.service` user unit and a `uaccess` udev rule for the panel (`87ad:70db`); `trcc system setup` also works but installs much more.

## Updating dwl

The compositor source came in with its history through `git subtree`, so upstream changes merge into `dwl/`:

```bash
git subtree pull --prefix=dwl https://codeberg.org/dwl/dwl.git main
```

The tree is based on the v0.9 release, not on upstream `main`; pass a release tag instead of `main` to stay on releases. `docs/dwl.md` lists which third-party patches and which of my own additions touch the C source, and what a trial merge against `main` looked like.

## History

Until November 2026 this repo held a Hyprland setup with a larger Quickshell shell (savpavi-shell), and before that Niri, Noctalia and DankMaterialShell layers. They are gone from the tree but remain in the git history. dwl lived in a separate repo until it was merged here.

## Licences and credits

- Everything outside `dwl/` that I wrote: MIT, see `LICENSE`.
- `dwl/`: GPL-3.0, with parts under the dwm, sway and tinywl licences (`dwl/LICENSE*`). The patches come from [dwl-patches](https://codeberg.org/dwl/dwl-patches).
- `templates/vesktop.css`: [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) matugen template, MIT © Avenge Media LLC (`templates/LICENSE-dms`).
- `templates/telegram.tdesktop-theme`: matugen-themes, MIT (`templates/LICENSE-matugen-themes`).
- `bar/scripts/claude-usage.sh`: claudeUsage DMS plugin, MIT © Bogdan Velicu.
- `wallpapers/omarchy/`: [basecamp/omarchy](https://github.com/basecamp/omarchy), MIT © David Heinemeier Hansson (`wallpapers/omarchy/UPSTREAM.md`).
- The wallpaper transition was inspired by pocket-dots; no code was taken from it.
