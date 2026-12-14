{ lib, config, pkgs, ...}:
  
{
  environment.systemPackages = with pkgs; [
    decibels #Audio Player
    gnome-calculator #Calculator
    gnome-calendar #Calendar
    snapshot #Camera
    gnome-characters #Characters
    gnome-clocks #Clocks
    gnome-connections #Connections
    gnome-console #Console
    gnome-contacts #Contacts
    baobab #Disk Usage Analyzer
    gnome-disk-utility #Disks
    simple-scan #Document Scanner
    papers #Document Viewer
    nautilus #Files
    gnome-font-viewer #Fonts
    yelp #Help
    loupe #Image Viewer
    gnome-logs #Logs
    gnome-maps #Maps
    gnome-music #Music
    #Settings (there isn't a package for it in nixpkgs)
    gnome-software #Software
    gnome-system-monitor #System Monitor
    gnome-text-editor #Text Editor
    gnome-tour #Tour
    showtime #Video Player
    gnome-weather #Weather
    epiphany #Web
  ];
}