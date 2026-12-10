# The system every host shares: imports the os/ modules (those that can be turned off have a
# switch, rem.<module>.enable; keyd, for now, only the host that uses it), declares rem.user and defines `ownPkgs` (the flake's own packages,
# ../pkgs) once for every os/ module.
# hosts/<host>/default.nix adds only what differs. Added to every host by mkHost in flake.nix.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    ./boot.nix
    ./system.nix
    ./network.nix
    ./audio.nix
    ./packages.nix
    ./tuning.nix
    ./rem-desktop
    ./gaming.nix
    ./ssh.nix
    ./nvidia.nix
    ./agents.nix
  ];

  options.rem.user = lib.mkOption {
    type = lib.types.nonEmptyStr;
    description = "The user the desktop is for: the login screen offers them, and policies name them.";
  };

  config._module.args.ownPkgs = import ../pkgs {
    inherit pkgs inputs;
    inherit (config.networking) hostName;
  };
}
