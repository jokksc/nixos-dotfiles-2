{ lib, config, pkgs, ...}:
let
  kittyConfPath = "${home.userConfigDirectory}/dotfiles/kitty/kitty.conf"
in
{
  programs.kitty.enable = true;
  
  home.file = {
    ".config/kitty/kitty.conf".source =
      config.lib.file.mkOutOfStoreSymlink "${kittyConfPath}";
  };
}