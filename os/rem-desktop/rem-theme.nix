# rem's look, system side: icon, GTK and Qt themes and the fonts, as Omarchy uses them. The theme
# itself (colours, wallpaper, cursor) is on the user side (home/rem-desktop/rem-theme.nix).
{
  lib,
  config,
  pkgs,
  ownPkgs,
  ...
}:

{
  config = lib.mkIf config.rem.desktop.enable {
    # Omarchy's envs.lua sets QT_QPA_PLATFORMTHEME=qtengine; Qt finds that plugin only through
    # QT_PLUGIN_PATH (as nixarchy does).
    environment.profileRelativeSessionVariables.QT_PLUGIN_PATH = [ "/lib/qt-6/plugins" ];

    # Adwaita icons (and the cursor), Adwaita-dark for GTK 3, qtengine (Qt platform theme reading
    # the current theme's colours) and WebP/TIFF codecs (via QT_PLUGIN_PATH).
    environment.systemPackages = [
      pkgs.adwaita-icon-theme
      pkgs.gnome-themes-extra
      pkgs.qtengine
      pkgs.qt6.qtimageformats
    ];

    # The shell draws with the `monospace` fontconfig alias and Nerd Font / Omarchy glyphs;
    # qtengine's config names Adwaita Sans for Qt apps.
    fonts.packages = [
      pkgs.nerd-fonts.jetbrains-mono
      pkgs.adwaita-fonts
      ownPkgs.omarchy # omarchy.ttf
    ];
    # mkDefault: another font replaces it instead of being added after it.
    fonts.fontconfig.defaultFonts.monospace = lib.mkDefault [ "JetBrainsMono Nerd Font" ];
  };
}
