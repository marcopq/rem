# The Home Manager config every host shares: imports the home/ modules all hosts use and defines
# `ownPkgs` (the flake's own packages, ../pkgs) once for every home/ module.
# hosts/<host>/home.nix adds only what differs. Added to every host by mkHome in flake.nix.
{
  pkgs,
  inputs,
  hostName,
  ...
}:

{
  imports = [
    ./lib.nix
    ./base.nix
    ./gaming.nix
    ./rem-desktop
    ./rem-sync.nix
  ];

  # Only light derivations are forced from home/ (no Qt, Hyprland or Quickshell evaluated).
  _module.args.ownPkgs = import ../pkgs { inherit pkgs inputs hostName; };
}
