{ lib, config, pkgs, ...}:
  
{
  services.xserver.enable = true;
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;

  # trim the bloat you don't want, e.g.:
  environment.gnome.excludePackages = with pkgs; [
    gnome-tour
    epiphany
  #  gnome-photos
  ];

  environment.systemPackages = with pkgs; [
    gnome-tweaks
    gnome-extension-manager
  ];

  home-manager.sharedModules = [(
    { config, pkgs, lib, ... }:
    {
      # GNOME-specific home-manager config goes here.
      # Uncomment/adjust as you figure out what you actually want.

      # One module per shell extension declared below, holding its dconf keys.
      imports = [
        ../../home/gnome-extension-appindicator.nix
        ../../home/gnome-extension-blur-my-shell.nix
        ../../home/gnome-extension-brightness-control-using-ddcutil.nix
        ../../home/gnome-extension-caffeine.nix
        ../../home/gnome-extension-copyous.nix
        ../../home/gnome-extension-dash-to-dock.nix
        ../../home/gnome-extension-medialine.nix
        ../../home/gnome-extension-tailscale-qs.nix
      ];

      dconf.settings = {
      #   "org/gnome/desktop/interface" = {
      #     color-scheme = "prefer-dark";
      #     clock-format = "24h";
      #   };
        "org/gnome/desktop/wm/preferences" = {
          button-layout = "appmenu:minimize,maximize,close";
        };
        "org/gnome/shell" = {
        #   favorite-apps = [
        #     "org.gnome.Nautilus.desktop"
        #     "zen-beta.desktop"
        #     "org.gnome.Console.desktop"
        #     "org.gnome.Ptyxis.desktop"
        #     "vesktop.desktop"
        #     "org.telegram.desktop.desktop"
        #     "obsidian.desktop"
        #     "spotify.desktop"
        #     "com.stremio.Stremio.desktop"
        #     "steam.desktop"
        #     "org.prismlauncher.PrismLauncher.desktop"
        #     "io.github.kolunmi.Bazaar.desktop"
        #     "org.gnome.Settings.desktop"
        #   ];
          always-show-log-out = true;
        };
        "org/gnome/desktop/peripherals/mouse" = {
          speed = -0.13;
        };
        "org/gnome/desktop/interface" = {
          # interface font; size 11 = GNOME default (scaling handled below)
          # font-name = "JetBrains Mono 11";
          text-scaling-factor = 1.15;
          # Force a VALID gtk-theme name. Electron/Chromium apps (Obsidian, …) derive
          # nativeTheme from the GTK theme plumbing, and a nonexistent theme name —
          # e.g. the 'io.elementary.stylesheet.blueberry' dconf value the Pantheon
          # session leaves behind — makes them race at startup and drop the portal's
          # "dark" answer, so they open light despite color-scheme=prefer-dark.
          # Resetting this key fixes that (tested 2026-12-15). Pantheon sets it again
          # when you log in there; HM re-applies it on the next rebuild/HM activation.
          gtk-theme = "Adwaita";
        };
        "org/gnome/desktop/input-sources" = {
          sources = [
            # [('xkb', 'us'), ('xkb', 'lt')]
            (lib.hm.gvariant.mkTuple [ "xkb" "us" ])
            (lib.hm.gvariant.mkTuple [ "xkb" "lt" ])
          ];
        };
        "org/gnome/desktop/search-providers" = {
          disabled = ["org.gnome.Nautilus.desktop"];
        };
      };

      # gnome shell extensions managed via home-manager
      # (requires the gnomeExtensions packages + gnome-shell-extensions module)
      home.packages = with pkgs; [
        gnomeExtensions.dash-to-dock
        gnomeExtensions.appindicator
        gnomeExtensions.blur-my-shell
        gnomeExtensions.brightness-control-using-ddcutil
        gnomeExtensions.caffeine
        gnomeExtensions.tailscale-qs
        gnomeExtensions.copyous
        gnomeExtensions.medialine
      ];
    }
  )];
}
