# The Home Manager config every host shares: imports every home/ module (each switched by its
# rem.<module>.enable, which follows the system's: `osConfig`) and defines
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
    ./agents.nix
    ./agent-sandbox.nix
  ];

  # Only light derivations are forced from home/ (no Qt, Hyprland or Quickshell evaluated).
  _module.args.ownPkgs = import ../pkgs { inherit pkgs inputs hostName; };
}
