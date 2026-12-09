# rem's desktop, user side: Hyprland (./hyprland.nix), Omarchy's shell (./rem-shell.nix) and the
# theme (./rem-theme.nix), plus what belongs to none of them: foot's config and the default apps
# for Omarchy's apps. The system side is os/hyprland.nix.
#
# Files the desktop itself rewrites are only seeded (remLib.seedFile, ./lib.nix): copied once when
# missing, so changes made in the desktop survive `nh home switch`. Delete one to get the default
# back. Those listed in ./rem-sync.nix are seeded from the copy saved in this repo: use
# `rem-sync restore` for them instead.
{
  config,
  lib,
  ownPkgs,
  remLib,
  ...
}:

{
  imports = [
    ./hyprland.nix
    ./rem-shell.nix
    ./rem-sync.nix
    ./rem-theme.nix
  ];

  # foot reads Omarchy's settings, which include the current theme's colours. Only seeded:
  # Omarchy's font and text-size commands edit it in place (omarchy-font-set,
  # omarchy-display-text-size), which a link into the store would break.
  home.activation.seedFootConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    remLib.seedFile {
      target = "${config.xdg.configHome}/foot/foot.ini";
      source = "${ownPkgs.omarchySrc}/config/foot/foot.ini";
    }
  );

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
