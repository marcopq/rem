# The system every host shares: imports the os/ modules all hosts use and defines `ownPkgs` (the
# flake's own packages, ../pkgs) once for every os/ module. hosts/<host>/default.nix adds only
# what differs. Added to every host by mkHost in flake.nix.
{
  config,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    ./base.nix
    ./cachyos.nix
    ./hyprland.nix
    ./gaming.nix
    ./ssh.nix
  ];

  _module.args.ownPkgs = import ../pkgs {
    inherit pkgs inputs;
    inherit (config.networking) hostName;
  };

  # Set once at install time; never change it afterwards.
  system.stateVersion = "27.05";
}
