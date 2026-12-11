# rem's desktop, user side: imports Hyprland, Omarchy's shell and the theme, and sets Omarchy's
# apps as the default for folders and images. The system side is os/rem-desktop, with the same
# pieces.
#
# Files the desktop itself rewrites are only seeded (remLib.seedFile): copied once when missing,
# so changes made in the desktop survive a switch. Delete one to get the default back. Those
# rem-config-sync handles (../rem-config.nix) are seeded from the saved copy: use
# `rem-config-restore` for them instead.
{
  config,
  lib,
  osConfig,
  ...
}:

{
  imports = [
    ./hyprland.nix
    ./rem-shell.nix
    ./rem-theme.nix
  ];

  options.rem.desktop.enable = lib.mkOption {
    type = lib.types.bool;
    default = osConfig.rem.desktop.enable;
    defaultText = lib.literalExpression "osConfig.rem.desktop.enable";
    description = "Whether to set up rem's desktop, user side. Follows the system's switch.";
  };

  config = lib.mkIf config.rem.desktop.enable {
    # Omarchy's apps: Folio for folders, Omaview for images.
    # mkDefault: an app the user picks replaces these instead of being added after them.
    xdg.mimeApps.defaultApplications = lib.mapAttrs (_: lib.mkDefault) (
      {
        "inode/directory" = [ "folio.desktop" ];
      }
      // lib.genAttrs [
        "image/png"
        "image/jpeg"
        "image/gif"
        "image/webp"
        "image/bmp"
        "image/tiff"
        "image/svg+xml"
        "image/x-icon"
        "image/x-tga"
        "image/x-portable-pixmap"
        "image/x-portable-graymap"
        "image/x-portable-bitmap"
        "image/x-xbitmap"
        "image/x-xpixmap"
        "image/heif"
        "image/heic"
        "image/avif"
        "image/jxl"
      ] (_: [ "omaview.desktop" ])
    );
  };
}
