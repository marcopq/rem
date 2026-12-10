# rem's desktop, user side: imports Hyprland, Omarchy's shell and the theme, and sets Omarchy's
# apps as the default for folders and images. The system side is os/rem-desktop, with the same
# pieces.
#
# Files the desktop itself rewrites are only seeded (remLib.seedFile): copied once when missing,
# so changes made in the desktop survive `nh home switch`. Delete one to get the default back.
# Those rem-sync keeps in this repo are seeded from the saved copy: use `rem-sync restore` for
# them instead.
{ lib, ... }:

{
  imports = [
    ./hyprland.nix
    ./rem-shell.nix
    ./rem-theme.nix
  ];

  # Omarchy's apps: Folio for folders, Omaview for images.
  xdg.mimeApps.defaultApplications = {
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
  ] (_: [ "omaview.desktop" ]);
}
