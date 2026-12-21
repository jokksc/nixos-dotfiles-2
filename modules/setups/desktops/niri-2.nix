{ lib, config, pkgs, inputs, ...}:

let
  # Inlined from pond.nix's programs.pond.ui.* — those options don't exist in
  # this module (programs.pond is pond's, not niri-2's), so pin them here.
  font = "Inter";
  textScale = 1.15;
  gtkXftDpi = toString (builtins.floor (builtins.div (builtins.mul 98304 (builtins.mul textScale 100)) 100));
in

{
  nix.settings.extra-substituters = [
    # niri: only useful if programs.niri.package points at inputs.niri again;
    # with the nixpkgs niri it comes from cache.nixos.org.
    "https://niri.cachix.org"
    "https://noctalia.cachix.org"
  ];
  nix.settings.extra-trusted-public-keys = [
    "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
    "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
  ];
  
  imports = [
    # inputs.niri.nixosModules.niri  # nixpkgs' own programs.niri module is used instead
    inputs.noctalia.nixosModules.default
    # Inter + JetBrains Mono + Apple Color Emoji for the defaultFonts below.
    ../../../modules/nixos/fonts-default.nix
    # inputs.stylix.nixosModules.stylix
  ];
  
  # Niri
  # ---
  programs.niri.enable = true;
  
  security.polkit.enable = true;
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.swaylock = {};
  
  environment.systemPackages = with pkgs; [ 
    swaylock
    swayidle
    xwayland-satellite
    nautilus
    xdg-utils
    wl-clipboard
    vicinae
    adwaita-icon-theme
    loupe
    papers
    gnome-text-editor
    file-roller
    gnome-disk-utility
    gvfs
    gnome-calendar
    decibels
    gnome-calculator
    gnome-clocks
    gnome-system-monitor
    showtime
    gnome-weather
    capitaine-cursors
  ];

  fonts.packages = [ pkgs.inter ];
  
  fonts.fontconfig.defaultFonts = {
    sansSerif = lib.mkDefault [ "Inter" ];
    serif = lib.mkDefault [ "Inter" ];
    monospace = lib.mkDefault [ "JetBrains Mono" ];
    emoji = lib.mkDefault [ "Apple Color Emoji" ];
  };
  
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
    # Qt apps scale point-sized fonts with this (GNOME's 1.15 text scale
    # equivalent; 96 × 1.15 = 110.4 → 110). Pixel-sized QML (noctalia's own
    # panels) is unaffected — use output scale for those.
    QT_FONT_DPI = toString (builtins.floor (builtins.div (builtins.mul 96 (builtins.mul textScale 100)) 100));
  };
  
  environment.etc = {
    "xdg/gtk-3.0/settings.ini".text = lib.mkDefault ''
      [Settings]
      gtk-theme-name=Adwaita
      gtk-icon-theme-name=Adwaita
      gtk-application-prefer-dark-theme=true
      gtk-font-name=${font} 11
      gtk-xft-dpi=${gtkXftDpi}
    '';
    "xdg/gtk-4.0/settings.ini".text = lib.mkDefault ''
      [Settings]
      gtk-theme-name=Adwaita
      gtk-icon-theme-name=Adwaita
      gtk-application-prefer-dark-theme=true
      gtk-font-name=${font} 11
      gtk-xft-dpi=${gtkXftDpi}
    '';
  };
  
  services.upower.enable = true;
  services.power-profiles-daemon.enable = true;
  
  services.gnome.evolution-data-server.enable = true;
  services.gnome.gnome-online-accounts.enable = true;

  # xdg.portal: nixpkgs' programs.niri module already sets config.niri
  # (default gnome/gtk) + xdg-desktop-portal-gnome — nothing to add here.

  services.greetd = {
    enable = true;
    settings.default_session = {
      command = "${pkgs.tuigreet}/bin/tuigreet --time --remember --cmd niri-session";
      user = "greeter";
    };
  };

  # Noctalia System things
  # ---
  programs.noctalia = {
    enable = true;
    recommendedServices.enable = true;
    # recommendedServices.enable = true;
    # Use upstream's prebuilt package straight from noctalia.cachix.org instead
    # of rebuilding the (large, ~hour) C++ tree against our nixpkgs.
    # package = inputs.noctalia.packages.${pkgs.stdenv.hostPlatform.system}.default;
  };

  home-manager.sharedModules = [(
    { config, lib, pkgs, ... }:
    let
      niriConfigPath = "${config.home.homeDirectory}/nixos-dotfiles-2/dotfiles/niri-2/config.kdl";
      noctaliaConfigPath = "${config.home.homeDirectory}/nixos-dotfiles-2/dotfiles/noctalia/config.toml";
    in
    {
      imports = [
        # Noctalia package (noctalia.cachix.org) + systemd user service that
        # starts the shell with the niri session. Without this import nothing
        # installs or starts the shell — programs.noctalia.enable at the
        # system level alone does nothing.
        ../../home/noctalia.nix
      ];
      
      home.file.".config/niri/config.kdl".source =
        config.lib.file.mkOutOfStoreSymlink niriConfigPath;
        
      # home.file.".config/noctalia/config.toml".source =
      #   config.lib.file.mkOutOfStoreSymlink noctaliaConfigPath;
        
      dconf.settings."org/gnome/desktop/interface" = {
        font-name = lib.mkDefault "${font} 11";
        text-scaling-factor = lib.mkDefault textScale;
        gtk-theme = lib.mkDefault "Adwaita";
        icon-theme = lib.mkDefault "Adwaita";
        color-scheme = lib.mkDefault "prefer-dark";
      };
      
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
    }
  )];
}