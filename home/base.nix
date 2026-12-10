# Home Manager basics on every host: the rem-* commands, default apps, fish, nix-index. Who the
# user is and their browser are the user's own (user/home.nix).
{
  inputs,
  ownPkgs,
  ...
}:

{
  imports = [
    inputs.nix-index-database.homeModules.nix-index
  ];

  home.packages = [
    # The user's own commands (rem-*, pkgs/rem-cli).
    ownPkgs.rem-cli
  ];

  xdg.mimeApps.enable = true;
  # Apps (Claude Code, System Settings, ...) rewrite this file when they register a handler;
  # without force the next activation fails because the backup from last time already exists.
  # Handlers worth keeping are declared in the module that installs the app (or user/).
  xdg.configFile."mimeapps.list".force = true;

  # Files from apps that are in the way on activation are renamed with this extension.
  home.backupFileExtension = "hm-backup";

  programs.home-manager.enable = true;
  programs.fish.enable = true;

  # Unknown command -> suggests the package that provides it; `, <program>` runs it without installing.
  programs.nix-index.enable = true;
  programs.nix-index-database.comma.enable = true;
}
