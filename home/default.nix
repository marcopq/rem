{ pkgs, inputs, ... }:

{
  imports = [
    ./plasma.nix
    inputs.nix-index-database.homeModules.nix-index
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
  # Apps (Claude Code, System Settings, ...) rewrite this file when they register a handler;
  # without force the next activation fails because the backup from last time already exists.
  # Handlers worth keeping are declared above or in the module that installs the app.
  xdg.configFile."mimeapps.list".force = true;

  programs.home-manager.enable = true;
  programs.fish.enable = true;

  # Unknown command -> suggests the package that provides it; `, <program>` runs it without installing.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;

  # GitHub CLI, also used by git as credential helper (`gh auth login` once, then `git push` works).
  programs.git = {
    enable = true;
    # GitHub noreply address, so commits made on any machine are attributed without exposing an email.
    settings.user = {
      name = "marcopq";
      email = "74911221+marcopq@users.noreply.github.com";
    };
  };
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = true;
  };
}
