# The system every host shares: imports every os/ module (those that can be turned off have a
# switch, rem.<module>.enable), declares rem.user and defines `ownPkgs` (rem's own packages,
# ../pkgs) once for every os/ module. rem's nixosModules.default, added to every host by
# lib.mkFlake; a user's user/os.nix and hosts/<host>/ add only what differs.
{
  config,
  lib,
  pkgs,
  remInputs,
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
    ./vm.nix
  ];

  options.rem.user = lib.mkOption {
    type = lib.types.nonEmptyStr;
    description = "The user the desktop is for: the login screen offers them, and policies name them.";
  };

  config._module.args.ownPkgs = import ../pkgs {
    inherit pkgs;
    inputs = remInputs;
    inherit (config.networking) hostName;
    inherit (config.rem) user;
  };
}
