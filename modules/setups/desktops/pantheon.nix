{ lib, config, pkgs, ...}:
  
{
  services.xserver.enable = true;
  services.desktopManager.pantheon.enable = true;
  
  home-manager.sharedModules = [
    (
      {
        config,
        lib,
        pkgs,
        inputs, 
        ...
      }:
      {
        imports = [
          ../../../modules/home/flatpak.nix
        ];
        
        services.flatpak.remotes = [
          {name = "appcenter"; location = "https://flatpak.elementary.io/repo.flatpakrepo";}
          {name = "flathub"; location = "https://dl.flathub.org/repo/flathub.flatpakrepo";}
        ];
      }
    )
  ];
}