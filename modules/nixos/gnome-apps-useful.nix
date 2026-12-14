{ lib, config, pkgs, ...}:
  
{
  environment.systemPackages = with pkgs; [
    decibels #Audio Player
    gnome-calculator #Calculator
    gnome-characters #Characters
    gnome-clocks #Clocks
    gnome-console #Console
    baobab #Disk Usage Analyzer
    gnome-disk-utility #Disks
    papers #Document Viewer
    nautilus #Files
    gnome-font-viewer #Fonts
    loupe #Image Viewer
    gnome-system-monitor #System Monitor
    gnome-text-editor #Text Editor
    showtime #Video Player
    gnome-weather #Weather
  ];
}