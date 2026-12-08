# Home Manager basics for marco on every host: user, browser, mime handlers, fish, nix-index.
{
  pkgs,
  inputs,
  ownPkgs,
  ...
}:

{
  imports = [
    inputs.nix-index-database.homeModules.nix-index
  ];

  home.username = "marco";
  home.homeDirectory = "/home/marco";
  home.stateVersion = "27.05";

  home.packages = with pkgs; [
    brave-origin
    # The user's own commands (rem-*, pkgs/rem-cli).
    ownPkgs.rem-cli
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
  # Apps (Claude Code, System Settings, ...) rewrite this file when they register a handler;
  # without force the next activation fails because the backup from last time already exists.
  # Handlers worth keeping are declared above or in the module that installs the app.
  xdg.configFile."mimeapps.list".force = true;

  # Files from apps that are in the way on activation are renamed with this extension.
  home.backupFileExtension = "hm-backup";

  programs.home-manager.enable = true;
  programs.fish.enable = true;

  # Unknown command -> suggests the package that provides it; `, <program>` runs it without installing.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;
}
