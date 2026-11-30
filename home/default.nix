{ pkgs, ... }:

{
  imports = [
    ./plasma.nix
  ];

  home.username = "marco";
  home.homeDirectory = "/home/marco";
  home.stateVersion = "27.05";

  home.packages = with pkgs; [
    brave-origin
  ];

  xdg.mimeApps = {
    enable = true;
    defaultApplications = {
      "text/html" = [ "brave-origin.desktop" ];
      "x-scheme-handler/http" = [ "brave-origin.desktop" ];
      "x-scheme-handler/https" = [ "brave-origin.desktop" ];
      "x-scheme-handler/about" = [ "brave-origin.desktop" ];
      "x-scheme-handler/unknown" = [ "brave-origin.desktop" ];
    };
  };

  programs.home-manager.enable = true;
  programs.fish.enable = true;
}
