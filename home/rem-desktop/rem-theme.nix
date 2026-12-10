# rem's look: the current Omarchy theme (fixed to Navy, pkgs/omarchy-theme), qtengine's config, GTK's
# settings and the cursor.
{
  config,
  lib,
  pkgs,
  ownPkgs,
  remLib,
  ...
}:

let
  theme = "${ownPkgs.omarchy-theme}/${ownPkgs.omarchy-theme.themePath}";
in
{
  config = lib.mkIf config.rem.desktop.enable {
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

    # GNOME's cursor (Omarchy sets only the size, 24, and installs adwaita-cursors on Arch). Also
    # the `default` theme in ~/.icons and ~/.local/share/icons: Hyprland, XWayland apps and
    # containers like Steam's, which ignore XCURSOR_THEME, fall back to it.
    home.pointerCursor = {
      enable = true;
      name = lib.mkDefault "Adwaita";
      package = lib.mkDefault pkgs.adwaita-icon-theme;
      size = lib.mkDefault 24;
    };

    # GTK as omarchy-theme-set-gnome leaves it for a dark theme: Adwaita-dark (GTK 3), dark
    # libadwaita, Adwaita icons. Plus the cursor.
    dconf.settings."org/gnome/desktop/interface" = lib.mapAttrs (_: lib.mkDefault) {
      color-scheme = "prefer-dark";
      gtk-theme = "Adwaita-dark";
      icon-theme = "Adwaita";
      cursor-theme = config.home.pointerCursor.name;
      cursor-size = config.home.pointerCursor.size;
      # Middle-click pastes the selection (Omarchy: install/user/first-run/gtk-primary-paste.sh).
      gtk-enable-primary-paste = true;
    };

    # No buttons in GTK header bars: windows are closed and moved with keybindings
    # (Omarchy: install/user/first-run/gtk-window-buttons.sh).
    dconf.settings."org/gnome/desktop/wm/preferences".button-layout = lib.mkDefault ":";
  };
}
