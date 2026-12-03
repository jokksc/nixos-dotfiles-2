# AGENTS.md

Notes for coding agents (and future me) working in this repo.

## Repo layout & conventions

- `hosts/<name>/` — one dir per machine. `configuration.nix` imports a **desktop module** plus host modules. `software.nix` is plain app packages.
- `modules/setups/desktops/` — desktop environments, each a **self-contained module that configures both system-level and home-manager options in one file** (`home-manager.sharedModules` inside). Import exactly ONE of these per host:
  - `gnome.nix` — full GNOME (GDM, gdm apps)
  - `niri.nix` — niri + noctalia shell
  - `pond.nix` — **currently active on jok-nixos**: niri + the Pond quickshell shell (see below)
- `modules/nixos/` — system modules, `modules/home/` — home-manager modules.
- `home-manager.sharedModules` is how system modules inject HM config. There is no separate `home.nix` for desktop stuff; user files are `hosts/<name>/home.nix` + `software.nix`.
- Hosts pass `inputs`, `primaryUser`, `hostname`, `unstable` via `specialArgs` (see `flake.nix` `mkHost`).

## Flake input rules (IMPORTANT)

- Every input that **builds software linked against graphics/system libs** MUST have `inputs.<name>.nixpkgs.follows = "nixpkgs"`. Otherwise the built binary carries its own (older) nixpkgs/glibc, and at runtime the system's mesa/nvidia EGL ICDs fail to load inside its process → GL apps get no GPU ("EGL_EXT_device_query not supported", no outputs, black screen). This bit us hard with `niri` (see NixOS/nixpkgs#575803). Rule of thumb: if it links Qt/GL/glibc and spawns subprocesses, it follows nixpkgs.
- `niri` input = **`github:bugeats/niri-flake/update-libdisplay-info`** (fork of sodiboo's flake). Needed because nixpkgs removed `libdisplay-info_0_2` and sodiboo's original stopped evaluating; the fork picks the right libdisplay-info per niri source.
- `pond` input = `github:bflycomputer/pond-interface` with **`flake = false`** — it's a raw quickshell/CMake source tree, not a flake.
- After changing `follows`/URLs: `nix flake lock --update-input <name>`, not just `nix flake lock`.

## The Pond desktop (`modules/setups/desktops/pond.nix`)

Pond is Butterfly's niri-based quickshell shell (upstream is for their Arch distro; there is no public Nix flake for it — hrtowii/dotfiles references a private one). `pond.nix` packages it from source:

- `pond-qml-modules` — builds the C++ QML plugins (`Pond.System` via root CMake, `Pond.Screenshot.Native` via `screenshot/native` CMake) with cmake+ninja; **needs** `pkg-config` + `glib` (KF6NetworkManagerQt's cmake config pkg-searches gio-2.0), `autoPatchelfHook`, and relaxes `find_package(Qt6 6.12)` → 6.11 via `postPatch` (delete that once nixpkgs has Qt 6.12). Result goes to `lib/qt-6/qml/Pond/*` and is exposed through `environment.sessionVariables.NIXPKGS_QT6_QML_IMPORT_PATH` (the env var nixpkgs' patched Qt reads).
- `pond-interface` — copies shell/lockscreen/config trees to `share/pond-interface` and rewrites upstream's hardcoded paths: `/usr/share/pond-interface` → store path, `/usr/bin/*` → `/run/current-system/sw/bin/*`, bare `"python3"` → a PyQt6+PyGObject python env. Provides `pond-shell` / `pond-lock` / `pond-suspend` wrappers.
- The shell autostarts via niri's included `config/niri/shell/config.kdl` (`spawn-sh-at-startup <store>/bin/pond-shell`), NOT via a home-manager spawn — the pond niri config is appended to the HM-generated config.kdl with `include ... optional=true` lines through a `programs.niri.finalConfig` apply hack (niri-flake validates the config at eval time; `optional=true` is what keeps that validation passing).
- Keybinds live in **two places**: HM settings (in `pond.nix`) and pond's included `config.kdl`/`cfg/*.kdl`. **Never duplicate a bind in both** — niri hard-errors on duplicate keybinds even across includes. Pond owns: `Alt+Space` (vicinae launcher — rebound from Mod+Space in the packaged config.kdl), `Mod+Space` (keyboard layout switch — rebound from Mod+K), `Mod+V` (clipboard), `Mod+L` (lock), all XF86 media/brightness keys, and the layer-rules for its wallpaper/panels. If you ever rebind a pond-owned key, patch the packaged `config.kdl` in the `pondPkg` installPhase (line-anchored sed; note BRE `+` is literal, `\+` is a regex metachar that silently matches nothing).
- `~/.config/niri/cfg/*.kdl` are **fully declarative**: declared in `pond.nix` (`pondCfgKdl` attrset) and symlinked into place by HM `home.file` (read-only store symlinks). There is NO copy-if-missing seeding anymore. To change keyboard layouts, window rules or outputs, edit `pondCfgKdl` and rebuild — do NOT hand-edit the files (changes get reverted on the next rebuild; pond's settings panels can no longer persist display/input changes). To run on another machine, duplicate `pond.nix` and edit the `display` entry (host-specific outputs). Historic note (still relevant for HM activation scripts in general): activation runs with `set -u` — assign all variables before use, and never rely on `concatMapStringsSep` spacing (a glued line caused two HM-boot failures; every generated shell line must end with a newline).
- NVIDIA: the **greeter** niri config gets `debug { render-drm-device "/dev/dri/renderD128"; }` appended (`greeterKdl`) — without it niri fails to init on this GPU. jok-nixos is a single-GPU RTX 3060 Ti; DP-1, 2560x1440@165.
- vicinae must be in the system profile AND its **server** must run (`systemd.user.services.vicinae`, wantedBy graphical-session.target) — `vicinae toggle` alone does nothing without the server.
- Settings panels (display/input) write `~/.config/niri/cfg/{display,input}.kdl` via `atomic_write` (`os.replace` swaps the HM symlink with a plain file) — since the cfg files are declarative symlinks, panel saves no longer persist (reverted on next rebuild, HM backs the plain file up to `*.backup`). The panels still *display* live state (they read `niri msg`).
- Don't import `pond.nix` together with `gnome.nix` (GDM vs SDDM conflict) or `niri.nix` (bind/package conflicts).

## Home-manager & HM activation gotchas

- HM runs at boot via `home-manager-<user>.service` — check failures with `journalctl -b --no-pager | grep hm-activate`. Failures here do NOT block the greeter.
- HM activation is evaluated twice effectively: build-time type checking + boot-time shell execution under `set -u`. **Test generated shell snippets** (e.g. `grep -A15 pondNiriCfg <hm-generation>/activate` + run the block in a fake `$HOME` with `set -eu`) before switching.
- Operator precedence trap: `lib.hm.dag.entryAfter [...] ''str'' + more` concatenates the returned SET, not the string. Parenthesize.
- `lib.hm.dag` only exists inside HM modules — write sharedModules entries as functions `({ config, lib, pkgs, ... }: { ... })`.
- `mkIf` guards values, not option *paths*: defining `stylix.*` errors when stylix isn't imported. Use `lib.optionals (options ? stylix)` on the merge list, and `options ?` (not `config ?`) to avoid infinite recursion.
- The user's flake sets `home-manager.backupFileExtension = "backup"`.

## This machine (jok-nixos) & debugging

- NVIDIA RTX 3060 Ti, `nvidia-drm.modeset=1 fbdev=1`, driver 595.x, Qt 6.11, glibc 2.44.
- Session: SDDM (wayland) → pond greeter (niri) → `niri` session, pond shell autostarts. Log off = `Mod+Shift+E` (niri quit).
- Diagnose live (the machine is reachable from this shell):
  - greeter/DM: `journalctl -b -u display-manager --no-pager | tail -60`
  - HM activation: `journalctl -b --no-pager | grep hm-activate`
  - shell IPC: `qs -c pond-shell ipc show` (targets: volume, brightness, media, settings, sidebar…)
  - EGL sanity: a tiny C test with `eglGetPlatformDisplayEXT(GBM, gbm_device_on_renderD128)` — if glvnd returns `EGL_NO_DISPLAY`, the vendor dispatch is broken; check `__EGL_VENDOR_LIBRARY_FILENAMES`, `/etc/egl/egl_external_platform.d/`, and glibc/vendor mismatches.
- `services.bootvine` is currently DISABLED (commented in `hosts/jok-nixos/configuration.nix`). It's a console boot animation; when enabled it hides the boot and makes a hanging greeter look like a frozen screen. If the boot hangs with it on, the display-manager is your suspect. `pond.plymouth.enable` auto-defaults to false when bootvine is enabled (don't run both).
- Fonts: default sans/serif → Onest, mono → JetBrains Mono, via `fonts.fontconfig.defaultFonts` (mkDefault). GTK text scaling lives in TWO places that must stay in sync: dconf `org.gnome.desktop.interface` (`font-name`, `text-scaling-factor` — **GTK-on-Wayland reads through the xdg portal, which beats settings.ini**) and `/etc/xdg/gtk-{3,4}.0/settings.ini` (`gtk-xft-dpi` = round(98304 × scale)). Qt apps get `QT_FONT_DPI`. Alacritty font via HM `programs.alacritty`. All driven by `programs.pond.ui.textScale` / `ui.font`. The pond shell's own panels are pixel-sized QML — only output scale (`Mod+Shift+Comma`) changes them.
- Icon theme: `adwaita-icon-theme` + `gtk-icon-theme-name=Adwaita` — the full GNOME suite used to provide it.
- Desktop apps (nautilus, loupe, papers, gnome-text-editor, file-roller, gnome-disk-utility, gvfs) are re-added in `pond.nix` since the GNOME module no longer provides them. gvfs is required for nautilus trash/network/MTP.

## Build & test workflow

- Evaluate fast: `nix eval --raw .#nixosConfigurations.jok-nixos.config.system.build.toplevel` (toplevel eval also runs niri-flake's `niri validate`).
- Inspect built results BEFORE switching: `nix build --no-link --print-out-paths .#nixosConfigurations.jok-nixos.config.system.build.toplevel`, then poke `$gen/etc/...`, `$gen/sw/...`, HM service ExecStart path.
- Build individual derivations: `nix build --no-link <drv>^*`.
- Switch: `sudo nixos-rebuild switch --flake .#jok-nixos` (needs the user's terminal, sudo requires password). Use `boot` when changing display manager/plymouth, then reboot.
- There is no CI. Don't commit `result` symlinks.

## Misc user preferences

- User: jokub, keyboard `us, lt, ru` with `grp:alt_shift_toggle` (declared in `pondCfgKdl.input` in `modules/setups/desktops/pond.nix`).
- Mouse wheel NOT inverted (`natural-scroll` only on touchpad).
- Old imperative vicinae state was wiped (backup: `/tmp/vicinae-backup-20261123.tar.gz`); vicinae config should be declared via HM `home.file.".config/vicinae/settings.json"` if customized.
