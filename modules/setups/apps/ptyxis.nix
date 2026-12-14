{ lib, config, pkgs, ...}:
  
{
  environment.systemPackages = with pkgs; [
    ptyxis
  ];
  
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
        dconf.settings = {
          "org/gnome/Ptyxis" = {
            default-profile-uuid = "c2549cd75fb724c291d7809e6a7b94a7";
            profile-uuids = [
              # "c2549cd75fb724c291d7809e6a7b94a7"
              "804c6c471acb34377c55ef4b6a7b94bb"
              # "5ac08b1ca1486480706b23956a7c3fd9"
              "17b1e13c6cd91753c8caa2b06ab833ee"
            ];
          };
          "org/gnome/Ptyxis/Profiles/17b1e13c6cd91753c8caa2b06ab833ee" = {
            custom-command = "distrobox enter --clean-path ubuntu-nvidia"
            label = "ubuntu"
            use-custom-command = true;
          };
          "org/gnome/Ptyxis/Profiles/804c6c471acb34377c55ef4b6a7b94bb" = {
            custom-command = "ssh jokub@100.108.73.44";
            label = "ubuntu-mac-mini";
            login-shell = false;
            palette = "Everforest";
            use-custom-command = true;
          }
        };
      }
    )
  ];
}