# rem's look: the current Omarchy theme (fixed to Navy, pkgs/omarchy-theme), qtengine's config and
# GTK's settings. Imported by home/rem-desktop.nix.
{
  config,
  lib,
  ownPkgs,
  remLib,
  ...
}:

let
  theme = "${ownPkgs.omarchy-theme}/${ownPkgs.omarchy-theme.themePath}";
in
{
  # What omarchy-theme-set would leave behind, fixed to one theme (pkgs/omarchy-theme/navy).
  home.file.".local/state/omarchy/current/theme".source = theme;
  home.file.".local/state/omarchy/current/theme.name".text = ownPkgs.omarchy-theme.themeName;
  home.file.".local/state/omarchy/current/background".source = "${theme}/backgrounds/navy.png";

  # Only seeded: Omarchy's theme switcher rewrites it (omarchy-theme-set-qt). Delete it to get
  # the default back.
  home.activation.seedQtengineConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    remLib.seedFile {
      target = "${config.xdg.configHome}/qtengine/config.json";
      source = "${ownPkgs.omarchySrc}/config/qtengine/config.json";
    }
  );

  # GTK as omarchy-theme-set-gnome leaves it for a dark theme: Adwaita-dark (GTK 3), dark
  # libadwaita, Adwaita icons. Plus the cursor.
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "Adwaita-dark";
    icon-theme = "Adwaita";
    cursor-theme = "Bibata-Modern-Classic";
    cursor-size = 24;
  };
}
