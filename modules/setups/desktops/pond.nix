# Pond — Butterfly's niri-based desktop shell
# ---
# Pond (https://github.com/bflycomputer/pond-interface) is a quickshell-based
# desktop shell for niri: wallpaper manager, modular sidebar, notifications,
# calendar, media/brightness/bluetooth/wifi panels, a session lockscreen and an
# SDDM greeter that boots into niri. It's the shell of Butterfly's Arch-based
# distro; this module packages the upstream quickshell sources for NixOS
# (mirroring their PKGBUILDs in bflycomputer/pond-pkgbuilds).
#
# Usage: import this file INSTEAD of gnome.nix / niri.nix in a host's
# configuration.nix (it starts SDDM and would clash with GDM):
#
#   ../../modules/setups/desktops/pond.nix
#
# Everything is opt-out-able through `programs.pond.*` below.
#
# How it works:
#   * `inputs.pond` is the raw quickshell/CMake source tree (flake = false).
#   * pond-qml-modules builds the C++ QML plugins (Pond.System, Pond.Screenshot.
#     Native) and assembles all `Pond.*` QML modules into `lib/qt-6/qml` — that
#     directory is put on the QML import path system-wide (nixpkgs patches Qt
#     to also read the `NIXPKGS_QT6_QML_IMPORT_PATH` env var).
#   * pond-interface ships the shell/lockscreen/greeter/niri-config trees under
#     `share/pond-interface` (upstream's hardcoded `/usr/share/pond-interface`
#     and `/usr/bin/*` paths are patched to store / system-profile paths), plus
#     PATH-wrapped `pond-shell` / `pond-lock` / `pond-suspend` wrappers.
#   * The niri config itself is a plain hand-editable file in the repo
#     (`dotfiles/niri/config.kdl`, host-set via `programs.pond.niri.configFile`)
#     linked out-of-store to `~/.config/niri/config.kdl`: edit + save → niri
#     hot-reloads, no rebuild. ALL keybinds (pond's and the session's) live in
#     that one file. The module generates exactly one include it references,
#     `~/.config/niri/cfg/shell-integration.kdl` (starts the pond shell; pond's
#     layer-rules) — the only piece that still needs nix store paths.
#
# Pond-owned keybinds (now declared in dotfiles/niri/config.kdl): Alt+Space
# launcher, Mod+Space switch-layout, Mod+V clipboard, Mod+L lock, all XF86
# media/brightness keys → routed through the pond shell via IPC.
{ lib, options, config, pkgs, inputs, ... }:

let
  cfg = config.programs.pond;
  system = pkgs.stdenv.hostPlatform.system;

  # Upstream quickshell/CMake sources (no flake, hence flake = false input).
  pondSrc = inputs.pond;
  pondDate = "2026-11-20";

  # Python used by the shell's settings panels / wallpaper / bluetooth helper.
  # Needs PyQt6 + PyGObject, so the QML files are patched to call this
  # interpreter by absolute path instead of bare `python3`.
  pythonEnv = pkgs.python3.withPackages (ps: with ps; [
    pyqt6
    pygobject3
  ]);

  runtimePath = lib.makeBinPath (
    with pkgs;
    [
      quickshell
      pythonEnv
      fastfetch
      networkmanager # nmcli
      iw
      zenity
      brightnessctl
      ddcutil
      upower
      systemd # systemctl
      pulseaudio # pactl
      wl-clipboard
      coreutils
    ]
  );

  # Store paths of the Qt/wayland/glib libraries the C++ QML plugins link.
  qtLibPath = lib.makeLibraryPath (with pkgs; [
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtsvg
    kdePackages.networkmanager-qt
    wayland
    glib
    stdenv.cc.cc
  ]);

  # ── C++ QML plugins + pure-QML Pond.* modules ──────────────────────────
  # Installed into lib/qt-6/qml so every Qt app (quickshell, the SDDM greeter)
  # can `import Pond.*` via the nixpkgs-patched import path env var.
  pondQml = pkgs.stdenv.mkDerivation {
    pname = "pond-qml-modules";
    version = "0.2.2-unstable-${pondDate}";

    src = pondSrc;

    nativeBuildInputs = with pkgs; [
      cmake
      ninja
      pkg-config # KF6NetworkManagerQt's cmake config pkg-searches gio-2.0
      autoPatchelfHook # gives the QML plugins proper rpaths in the store
    ];
    # QML plugin libraries, not wrapped applications.
    dontWrapQtApps = true;

    # Pond asks for Qt >= 6.12; nixpkgs' qt6 is a minor release behind. Relax
    # the floor — remove this once your nixpkgs pin ships Qt 6.12.
    postPatch = ''
      substituteInPlace CMakeLists.txt --replace-fail 'Qt6 6.12' 'Qt6 6.11'
    '';
    buildInputs = with pkgs; [
      qt6.qtbase
      qt6.qtdeclarative
      qt6.qtsvg
      kdePackages.networkmanager-qt
      glib
      wayland
    ];

    configurePhase = ''
      runHook preConfigure
      # NOTE: -S . (not $src) so the postPatch'd source tree is used.
      # BUILD_WITH_INSTALL_RPATH bakes the install rpath at build time (no
      # /build references in the installed .so); autoPatchelfHook then
      # tightens it up.
      cmake -S . -B build-system -G Ninja \
        -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
        -DCMAKE_INSTALL_RPATH='$ORIGIN:${qtLibPath}' \
        -DCMAKE_PREFIX_PATH="${
          lib.makeSearchPath "lib/cmake" [
            (lib.getDev pkgs.qt6.qtbase)
            (lib.getDev pkgs.qt6.qtdeclarative)
            (lib.getDev pkgs.qt6.qtsvg)
            (lib.getDev pkgs.kdePackages.networkmanager-qt)
          ]
        }"
      cmake -S screenshot/native -B build-shot -G Ninja \
        -DCMAKE_BUILD_WITH_INSTALL_RPATH=ON \
        -DCMAKE_INSTALL_RPATH='$ORIGIN:${qtLibPath}' \
        -DCMAKE_INSTALL_PREFIX=/ \
        -DCMAKE_PREFIX_PATH="${
          lib.makeSearchPath "lib/cmake" [
            (lib.getDev pkgs.qt6.qtbase)
            (lib.getDev pkgs.qt6.qtdeclarative)
            (lib.getDev pkgs.qt6.qtsvg)
          ]
        }" \
        -DCMAKE_INSTALL_RPATH='$ORIGIN'
      runHook postConfigure
    '';

    buildPhase = ''
      runHook preBuild
      cmake --build build-system --target pond_systemplugin
      cmake --build build-shot
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      mkdir -p "$out/lib/qt-6/qml/Pond/System" "$out/lib/qt-6/qml/Pond/Screenshot"

      # Pond.System — C++ QML plugin (Logind / NetworkStatus / CapsLock).
      # Mirrors the upstream pond-lockscreen PKGBUILD layout.
      cp -r build-system/Pond/System/. "$out/lib/qt-6/qml/Pond/System/"
      install -Dm755 build-system/libpond_system.so \
        -t "$out/lib/qt-6/qml/Pond/System/"

      # Pond.Screenshot (+ Pond.Screenshot.Native C++ drag plugin).
      cp "$src/screenshot/qmldir" "$src/screenshot/State.qml" \
        "$src/screenshot/Preview.qml" "$src/screenshot/clipboard.py" \
        "$out/lib/qt-6/qml/Pond/Screenshot/"
      cp -r "$src/screenshot/assets" "$out/lib/qt-6/qml/Pond/Screenshot/assets"
      DESTDIR="$out/qml-install" cmake --install build-shot
      cp -r "$out/qml-install/lib/qt6/qml/Pond/Screenshot/Native" \
        "$out/lib/qt-6/qml/Pond/Screenshot/Native"
      rm -rf "$out/qml-install"

      # Pond.Wallpaper (layer-shell wallpaper) — pure QML + prebuilt shaders.
      mkdir -p "$out/lib/qt-6/qml/Pond/Wallpaper" "$out/lib/qt-6/qml/Pond/Daylight"
      cp "$src/wallpaper/desktop/qmldir" "$src/wallpaper/desktop/Window.qml" \
        "$src/wallpaper/desktop/Content.qml" "$src/wallpaper/desktop/Reveal.qml" \
        "$src/wallpaper/desktop/dither.frag.qsb" \
        "$out/lib/qt-6/qml/Pond/Wallpaper/"
      cp "$src/wallpaper/daylight/qmldir" "$src/wallpaper/daylight/Sky.qml" \
        "$src/wallpaper/daylight/SkyState.js" "$src/wallpaper/daylight/sky.frag.qsb" \
        "$out/lib/qt-6/qml/Pond/Daylight/"
      runHook postInstall
    '';

    meta = {
      description = "Pond C++/QML modules (Pond.System, Pond.Wallpaper, Pond.Daylight, Pond.Screenshot)";
      license = lib.licenses.bsd3;
      platforms = lib.platforms.linux;
    };
  };

  # ── The interface itself (shell, lockscreen, greeter, niri config) ─────
  pondPkg = pkgs.stdenvNoCC.mkDerivation {
    pname = "pond-interface";
    version = "0.2.2-unstable-${pondDate}";

    src = pondSrc;

    nativeBuildInputs = with pkgs; [
      makeWrapper
    ];

    installPhase = ''
      runHook preInstall
      local share="$out/share/pond-interface"
      mkdir -p "$share" "$out/bin"

      cp -r shell lockscreen config "$share/"
      mkdir -p "$share/wallpaper"
      cp -r wallpaper/control.py wallpaper/catalog.json "$share/wallpaper/"
      cp -r wallpaper/included "$share/wallpaper/included"
      rm -rf "$share/shell/settings/information/__pycache__"

      # Rewrite upstream's hardcoded paths for the store + NixOS:
      #   /usr/share/pond-interface → this package's share dir
      #   "/usr/bin/…               → the system profile
      #   bare "python3"            → our PyQt6 interpreter
      #   the niri-config spawn of the shell → our PATH-wrapped launcher
      substituteInPlace "$share/shell/shell.qml" \
        --replace-fail '/usr/share/pond-interface' "$share"
      substituteInPlace "$share/shell/settings/session.py" \
        --replace-fail '/usr/share/pond-interface' "$share"
      find "$share" \( -name '*.qml' -o -name '*.py' -o -name '*.kdl' \) -type f | while read -r f; do
        sed -i -e "s|/usr/share/pond-interface|$share|g" \
               -e 's|/usr/bin/|/run/current-system/sw/bin/|g' \
               -e 's|"python3"|"${pythonEnv}/bin/python3"|g' "$f"
      done
      sed -i -e 's|"qs -c pond-shell"|"'"$out"'/bin/pond-shell"|g' \
        "$share/config/niri/shell/config.kdl"
      # User's keybind preference: launcher on Alt+Space, layout switch on
      # Meta+Space (line-anchored so only the key positions change; BRE: a
      # bare + is literal).
      sed -i -e 's|^    Mod+Space |    Alt+Space |' \
             -e 's|^    Mod+K |    Mod+Space |' \
        "$share/config/niri/shell/config.kdl"

      # PATH-wrapped quickshell so every `qs`/`python3`/… child sees its tools.
      makeWrapper "${pkgs.quickshell}/bin/qs" "$out/bin/pond-shell" \
        --add-flags "-c pond-shell" \
        --prefix PATH : "${runtimePath}"

      makeWrapper "${pythonEnv}/bin/python3" "$out/bin/pond-lock" \
        --add-flags "$share/shell/settings/session.py lock" \
        --prefix PATH : "${runtimePath}"
      makeWrapper "${pythonEnv}/bin/python3" "$out/bin/pond-suspend" \
        --add-flags "$share/shell/settings/session.py suspend" \
        --prefix PATH : "${runtimePath}"
      runHook postInstall
    '';

    meta = {
      description = "Pond desktop shell for niri (quickshell)";
      homepage = "https://github.com/bflycomputer/pond-interface";
      license = lib.licenses.bsd3;
      platforms = lib.platforms.linux;
    };
  };

  greeterDir = "${pondPkg}/share/pond-interface/lockscreen";

  # Upstream's greeter niri config, extended with the NVIDIA render-device
  # pin. Without it niri can fail to initialize the display on NVIDIA (same
  # as modules/home/niri.nix does for the regular session).
  greeterKdl = pkgs.writeText "pond-greeter-niri.kdl" (
    builtins.readFile "${pondPkg}/share/pond-interface/lockscreen/greeter/niri.kdl"
    + ''

    debug {
        render-drm-device "/dev/dri/renderD128"
    }
    ''
  );

  # Confirmed session lock, reused by keybinds and the before-sleep hook.
  # The pond-before-sleep script goes into the system profile (spawned by
  # swayidle from the user's niri config, so it must resolve via
  # /run/current-system/sw/bin — see environment.systemPackages below).
  beforeSleep = pkgs.writeShellScriptBin "pond-before-sleep" ''
    if ! ${lib.getExe' pkgs.coreutils "timeout"} 4s "${pondPkg}/bin/pond-lock"; then
      ${lib.getExe' pkgs.util-linux "logger"} -t pond-lock 'Session lock was not confirmed before sleep'
      exit 1
    fi
  '';

  # ── Fonts ──────────────────────────────────────────────────────────────
  # Onest (UI) and Pond Gramercy (display) aren't in nixpkgs; Advent Pro is
  # used by the clock. IBM Plex Mono + JetBrains Mono come from nixpkgs.
  # Pond Gramercy is vendored here like upstream Arch does (fetched from
  # hrtowii's dotfiles, which vendored it for the same reason).
  pondGramercyWeights = [
    "Black" "BlackItalic" "Bold" "BoldItalic" "Book" "BookItalic"
    "Light" "LightItalic" "Medium" "MediumItalic" "Regular" "RegularItalic"
    "Super" "SuperItalic" "Thin" "ThinItalic"
  ];

  pondGramercyHashes = {
    Black = "sha256-4R4ZzdL0BTn/+m2p3JzfAZvYFL/BwmJkrKNZpQUd+34=";
    BlackItalic = "sha256-0LSiDyKKoZrrCCBE3Mt17uPvo2/F7LQbou+Kh6Nwm3s=";
    Bold = "sha256-uInb+Cdn6tHsMQAj+v9yIEJJb+GjEOQpFbz5fcGdv4M=";
    BoldItalic = "sha256-McsNTAMLoHLpRRp8d9LRM/5OtxAGH+alTnhr2DGhgBo=";
    Book = "sha256-ZfMiorPmAn3OCR3u8M3l+0jQnj9GMNhsAeyQqc92piQ=";
    BookItalic = "sha256-8YAE0SZVPOFhJbqnvEl7Ejqpqd1887ZVeHpWmAipijs=";
    Light = "sha256-zYfDTRVC9lmQ4eITuVUyKfogvp+QhD+5y7cE/qWilLc=";
    LightItalic = "sha256-tp5XT6vOtyCDgiujv1MqPfUJwXkYvAoRNuSGjrRWUo4=";
    Medium = "sha256-6ivirEWOdisazmdBrS7wAti8Mkr+UDIWzhG3YvzuVHY=";
    MediumItalic = "sha256-vzMJLvzfHPCv1uBBTOdGiZflBiYFk7H5P3Rj582uh8E=";
    Regular = "sha256-5liqJMbZIaPSFgF422kcJohUZ1neolH0FJWnwJP2EHw=";
    RegularItalic = "sha256-HdUZ3SXh9p8A7DS2FcAPdDrRDlk1lj/2PHX0pHqWW/4=";
    Super = "sha256-JIze+6PGjJSCphzDZ78GF/jC5w9at6iM86cvz8zhNbI=";
    SuperItalic = "sha256-cN/REc6b3e6gHcRnd6nUpDh0NFGgQax8fQyzjkAYyvg=";
    Thin = "sha256-cO+bAuzUE5J7OkpoV51+za2ZM/4MDLuDl9j3QqhrOUo=";
    ThinItalic = "sha256-/flZmjuiOfLOlXPhflVsyZm3Vw/2LR2kuG+4RQ8hKMY=";
  };

  pondFonts = pkgs.linkFarm "pond-fonts" (
    [
      {
        name = "share/fonts/truetype/Onest.ttf";
        path = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/google/fonts/main/ofl/onest/Onest%5Bwght%5D.ttf";
          hash = "sha256-lmxcKbR1XahLaFTVwh3U6qJCAiXQ6YdN5gLeF21KnzE=";
        };
      }
      {
        name = "share/fonts/truetype/AdventPro.ttf";
        path = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/google/fonts/main/ofl/adventpro/AdventPro%5Bwdth,wght%5D.ttf";
          hash = "sha256-tgqykguJvcS32t+ygsraxuA4M+eoCET56sCWNZsrl2Y=";
        };
      }
    ]
    ++ map (weight: {
      name = "share/fonts/opentype/PondGramercy-${weight}.otf";
      path = pkgs.fetchurl {
        url = "https://raw.githubusercontent.com/hrtowii/dotfiles/53b79a0a01b52e7156d47dbe7d0c65dbc7abe8c3/nixos/home-manager/fonts/otf-pond-gramercy/PondGramercy-${weight}.otf";
        hash = pondGramercyHashes.${weight};
      };
    }) pondGramercyWeights
  );

  # ── Plymouth theme ─────────────────────────────────────────────────────
  pondPlymouth = pkgs.runCommand "pond-plymouth-theme" { } ''
    install -Dm644 -t "$out/share/plymouth/themes/pond" \
      "${pondSrc}/plymouth/pond.plymouth" "${pondSrc}/plymouth/pond.script"
    install -Dm644 -t "$out/share/plymouth/themes/pond/assets" \
      "${pondSrc}"/plymouth/assets/*.png
  '';

  # ── Generated niri include: pond shell plumbing ───────────────────────
  # Included from the bottom of the user's niri config (dotfiles/niri/
  # config.kdl → ~/.config/niri/config.kdl). This is the only piece of the
  # niri config that still comes from nix, because these lines need store
  # paths: starting the pond shell and its display publisher. It also carries
  # pond's own layer-rules / gesture tuning (tied to pond layer namespaces).
  # Everything else — binds, input, outputs, layout, rules, animations —
  # lives in the user's config.kdl and hot-reloads on save, no rebuild.
  pondShellInclude = lib.optionalString cfg.shell.enable ''
    // Pond shell integration — GENERATED by modules/setups/desktops/pond.nix.
    // Included from the bottom of ~/.config/niri/config.kdl. Don't edit by
    // hand: this file carries nix store paths, change it in the nix module.
    spawn-sh-at-startup "${pondPkg}/bin/pond-shell"
    spawn-at-startup "${pythonEnv}/bin/python3" "${pondPkg}/share/pond-interface/shell/settings/display/control.py" "publish"

    // Keep sidebar drags from panning the tiling view at a screen edge.
    gestures {
        dnd-edge-view-scroll {
            max-speed 0
        }
    }

    // Keep the wallpaper stationary behind workspaces and the overview.
    layer-rule {
        match namespace="^pond-wallpaper$"
        place-within-backdrop true
    }

    layer-rule {
        match namespace="^pond-((sidebar|volume|brightness|keyboard)$|calendar-|battery-|notification-|settings-)"
        match namespace="^vicinae$"
        background-effect {
            xray false
            saturation 1.0
        }
    }
  '';

  # GTK stores font DPI in 1024ths of a point: 96 dpi * 1024 = 98304 base.
  gtkXftDpi = toString (builtins.floor (builtins.div (builtins.mul 98304 (builtins.mul cfg.ui.textScale 100)) 100));
in
{
  # Brings in programs.niri (flake settings module + home-manager integration).
  imports = [ 
    inputs.niri.nixosModules.niri 
    ../../nixos/gnome-apps-useful.nix
  ];

  options.programs.pond = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable the Pond desktop shell. Importing this module opts you in; set to false to make it a no-op.";
    };

    shell.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the Pond quickshell shell (started from niri's included config.kdl).";
    };

    lockscreen.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Pond session lockscreen (quickshell session-lock + PAM) and idle locking.";
    };

    greeter.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Use the Pond SDDM greeter (niri-backed login screen). Conflicts with GDM.";
    };

    plymouth.enable = lib.mkOption {
      type = lib.types.bool;
      # Default off when bootvine (which owns the boot console) is enabled —
      # the two splash systems don't get along.
      default = !(options ? services.bootvine);
      defaultText = "true unless bootvine is enabled (then false)";
      description = "Butterfly's plymouth boot animation.";
    };

    fastfetch.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "fastfetch (system info panel in the shell).";
    };

    niri.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Home-manager niri integration: pond keybinds, autostart and config includes.";
    };

    niri.configFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Absolute path (a string, not a ./path literal — those get copied into
        the nix store and would freeze your edits) of the hand-editable niri
        config.kdl to use as the session config. It is linked out-of-store to
        ~/.config/niri/config.kdl, so editing it hot-reloads niri — no rebuild.
        Example: "/home/jokub/nixos-dotfiles-2/dotfiles/niri/config.kdl".
        The file must end with: include "./cfg/shell-integration.kdl" optional=true
      '';
    };

    ui.textScale = lib.mkOption {
      type = lib.types.float;
      default = 1.15;
      description = ''
        GNOME-style text-only scaling (like gsettings text-scaling-factor).
        Scales font rendering in GTK apps, Qt apps and the terminal without
        enlarging layout elements. 1.0 = 100%. The pond shell's own panels use
        pixel-sized fonts and are unaffected — use output scale for those.
      '';
    };

    ui.font = lib.mkOption {
      type = lib.types.str;
      default = "Onest";
      description = "Default UI font for GTK apps.";
    };
  };



  config = lib.mkIf cfg.enable (
    lib.mkMerge (
      [
      {
        # niri itself — pond needs recent niri (layer-rule background-effect
        # etc.), so use the flake's unstable build instead of niri-stable.
        programs.niri.enable = true;
        programs.niri.package = lib.mkDefault inputs.niri.packages.${system}.niri-unstable;

        fonts.packages = [
          pondFonts
          pkgs.jetbrains-mono
          pkgs.ibm-plex
        ];

        # Make the pond look the default everywhere: without this everything
        # that doesn't hardcode a font (GTK apps, terminals without a config,
        # Qt fallbacks) lands on DejaVu Sans.
        fonts.fontconfig.defaultFonts = {
          sansSerif = lib.mkDefault [ "Onest" ];
          serif = lib.mkDefault [ "Onest" ];
          monospace = lib.mkDefault [ "JetBrains Mono" ];
          emoji = lib.mkDefault [ "Apple Color Emoji" ];
        };

        environment.systemPackages =
          with pkgs;
          [
            pondPkg
            # pond-before-sleep: confirmed-lock-before-suspend hook, spawned by
            # swayidle from the user's niri config via the profile path.
            beforeSleep
            quickshell
            capitaine-cursors
            xdg-utils
            wl-clipboard
            vicinae # the launcher pond's Mod+Space/Mod+V spawn (system profile
            # path, patched into the included config.kdl)
            # niri (25.08+) auto-spawns xwayland-satellite and sets DISPLAY for
            # X11 apps (Minecraft, older GTK/Qt tools) — only if it's in PATH.
            xwayland-satellite
          ]
          ++ lib.optionals cfg.shell.enable [
            # Core desktop apps that used to come with the full GNOME suite
            # (services.desktopManager.gnome.enable): files, images, pdfs,
            # text, archives, disks. gvfs gives nautilus trash/network/MTP.
            nautilus
            adwaita-icon-theme # GTK icons (used to come with the GNOME suite)
            loupe # image viewer
            papers # pdf viewer
            gnome-text-editor
            file-roller
            gnome-disk-utility
            gvfs
            gnome-calendar
            decibels
            gnome-calculator
            gnome-clocks
            papers
            gnome-system-monitor
            showtime
            gnome-weather
          ]
          ++ lib.optional cfg.fastfetch.enable fastfetch
          ++ lib.optional cfg.shell.enable swayidle;

        environment.sessionVariables = {
          NIXOS_OZONE_WL = "1";
          NIXPKGS_QT6_QML_IMPORT_PATH = [ "${pondQml}/lib/qt-6/qml" ];
          # Qt apps scale point-sized fonts with this (the pond shell uses
          # pixel sizes, so it is unaffected).
          QT_FONT_DPI = toString (
            builtins.floor (builtins.div (builtins.mul 96 (builtins.mul cfg.ui.textScale 100)) 100)
          );
        } // lib.optionalAttrs cfg.lockscreen.enable {
          POND_PAM_SERVICE = "pond-lockscreen";
        };

        # GTK defaults from upstream (dark theme) plus our font/text scaling.
        # gtk-xft-dpi is GNOME's text-scaling-factor equivalent; GTK3 and GTK4
        # both read it from these ini files. mkDefault so other modules can
        # override.
        environment.etc = {
          "xdg/gtk-3.0/settings.ini".text = lib.mkDefault ''
            [Settings]
            gtk-theme-name=Adwaita
            gtk-icon-theme-name=Adwaita
            gtk-application-prefer-dark-theme=true
            gtk-font-name=${cfg.ui.font} 11
            gtk-xft-dpi=${gtkXftDpi}
          '';
          "xdg/gtk-4.0/settings.ini".text = lib.mkDefault ''
            [Settings]
            gtk-theme-name=Adwaita
            gtk-icon-theme-name=Adwaita
            gtk-application-prefer-dark-theme=true
            gtk-font-name=${cfg.ui.font} 11
            gtk-xft-dpi=${gtkXftDpi}
          '';
        };

        # Desktop services the shell talks to over DBus.
        services.upower.enable = true;
        services.power-profiles-daemon.enable = true;
        services.pipewire = {
          enable = lib.mkDefault true;
          pulse.enable = lib.mkDefault true;
        };
        networking.networkmanager.enable = lib.mkDefault true;
        hardware.bluetooth.enable = lib.mkDefault true;

        # Calendar backend for gnome-calendar. It doesn't store events itself —
        # it reads them through evolution-data-server (EDS) D-Bus services, and
        # accounts come from gnome-online-accounts (goa-daemon). On GNOME these
        # were pulled in by services.desktopManager.gnome.enable; under pond
        # they must be enabled explicitly or gnome-calendar shows nothing.
        # The user's calendar is a Radicale CalDAV account (webdav provider in
        # ~/.config/goa-1.0/accounts.conf); its password lives in gnome-keyring.
        services.gnome.evolution-data-server.enable = true;
        services.gnome.gnome-online-accounts.enable = true;
        # GLib TLS module so EDS can talk https to the CalDAV server.
        services.gnome.glib-networking.enable = true;
      }

      (lib.mkIf cfg.lockscreen.enable {
        # quickshell's PamContext reads $POND_PAM_SERVICE from /etc/pam.d.
        security.pam.services.pond-lockscreen = { };
      })

      (lib.mkIf cfg.plymouth.enable {
        boot.plymouth = {
          enable = true;
          theme = "pond";
          themePackages = [ pondPlymouth ];
        };
      })
    ]
    ++ lib.optionals (options ? stylix) [
      # Keep stylix from fighting over the boot splash.
      (lib.mkIf cfg.plymouth.enable { stylix.targets.plymouth.enable = false; })
    ]
    ++ [

      (lib.mkIf cfg.greeter.enable {
        # Pond's greeter is an SDDM theme whose Main.qml is loaded inside niri
        # (upstream ships the exact same sddm.conf.d snippet).
        services.displayManager.sddm = {
          enable = true;
          wayland.enable = true;
          theme = "greeter";
          settings = {
            General.GreeterEnvironment = "NIXPKGS_QT6_QML_IMPORT_PATH=${pondQml}/lib/qt-6/qml";
            Theme.ThemeDir = greeterDir;
            Wayland.CompositorCommand =
              "${lib.getExe config.programs.niri.package} --config ${greeterKdl}";
          };
          extraPackages = [ pondPkg pondQml ];
        };
      })

      (lib.mkIf cfg.niri.enable {
        home-manager.sharedModules = [
          ({ config, lib, pkgs, ... }: {
            # The niri session config is the user's hand-editable file
            # (programs.pond.niri.configFile), linked OUT of the store so
            # editing it hot-reloads niri — no rebuild. niri-flake generates
            # no config because programs.niri.settings is left unset here
            # (cfg.finalConfig stays null → its xdg.configFile is disabled).
            # All binds — pond's and the session's — live in that file now.
            home.file.".config/niri/config.kdl".source =
              config.lib.file.mkOutOfStoreSymlink
                (if cfg.niri.configFile == null then
                  throw "programs.pond.niri.configFile: set it to the absolute path of your niri config.kdl (e.g. \"/home/jokub/nixos-dotfiles-2/dotfiles/niri/config.kdl\")"
                else
                  cfg.niri.configFile);

            # The one generated include the user's config references at its
            # bottom: pond's store-path plumbing (shell spawn + layer-rules).
            home.file.".config/niri/cfg/shell-integration.kdl".text = pondShellInclude;

            home.packages = [ pkgs.capitaine-cursors ];

            # GTK apps on Wayland read settings through xdg-desktop-portal,
            # which serves gsettings/dconf — that overrides the settings.ini
            # files. Keep the interface font/scale in dconf, in sync with
            # cfg.ui.textScale.
            dconf.settings."org/gnome/desktop/interface" = {
              font-name = lib.mkDefault "${cfg.ui.font} 11";
              text-scaling-factor = lib.mkDefault cfg.ui.textScale;
              gtk-theme = lib.mkDefault "Adwaita";
              icon-theme = lib.mkDefault "Adwaita";
              color-scheme = lib.mkDefault "prefer-dark";
            };

            # Terminal font at ~115% of alacritty's 11pt default.
            programs.alacritty = {
              enable = true;
              settings.font.size = lib.mkDefault 12.5;
            };

            # The launcher server (Mod+Space = `vicinae toggle`).
            systemd.user.services.vicinae = {
              Unit = {
                Description = "Vicinae launcher server";
                After = [ "graphical-session.target" ];
                PartOf = [ "graphical-session.target" ];
              };
              Service = {
                ExecStart = "${pkgs.vicinae}/bin/vicinae server";
                Restart = "on-failure";
                RestartSec = 2;
              };
              Install = { WantedBy = [ "graphical-session.target" ]; };
            };

            # `qs -c pond-shell` resolution (like upstream's /etc/xdg symlink).
            # (The old ~/.config/niri/shell symlink and declarative cfg/*.kdl
            # files are gone: the session config is dotfiles/niri/config.kdl
            # and the only generated include is cfg/shell-integration.kdl
            # above. Pond's display/input settings panels still can't persist
            # — they write cfg/{display,input}.kdl, which nothing includes.)
            home.file.".config/quickshell/pond-shell".source =
              "${pondPkg}/share/pond-interface/shell";

            # Pond Screenshot / wallpaper want somewhere to live.
            home.activation.pondDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
              mkdir -p "$HOME/.config/pond-interface" "$HOME/Pictures/Wallpapers"
            '';
          })
        ];
      })
      ]
    )
  );
}
