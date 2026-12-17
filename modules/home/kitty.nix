{ lib, config, pkgs, ...}:
let
  kittyConfPath = "${config.home.homeDirectory}/nixos-dotfiles-2/dotfiles/kitty";
in
{
  home.packages = with pkgs; [
    kitty
  ];
  
  home.file = {
    ".config/kitty/kitty.conf".source =
      config.lib.file.mkOutOfStoreSymlink "${kittyConfPath}/kitty.conf";
  };
}