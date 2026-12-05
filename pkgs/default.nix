# Omarchy's packages, built the same way by os/hyprland.nix and home/hyprland.nix.
{ pkgs, inputs }:

rec {
  folio = pkgs.callPackage ./folio { };
  omasnap = pkgs.callPackage ./omasnap { };
  omarchy-shell = pkgs.callPackage ./omarchy-shell {
    src = inputs.omarchy;
    inherit folio omasnap;
  };
}
