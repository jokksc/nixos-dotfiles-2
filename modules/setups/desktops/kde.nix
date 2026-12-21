{ lib, config, pkgs, ...}:
  
{
  services.desktopManager.plasma6.enable = true;
  services.displayManager.plasma-login-manager.enable = true;
  
  services.xserver.enable = true;
}