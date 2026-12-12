# The Home Manager config every host shares: imports every home/ module (each switched by its
# rem.<module>.enable, which follows the system's: `osConfig`) and defines `ownPkgs` (rem's own
# packages, ../pkgs) once for every home/ module. rem's homeModules.default, added to every host by
# lib.mkFlake; a user's user/home.nix and hosts/<host>/home.nix add only what differs.
{
  lib,
  pkgs,
  remInputs,
  osConfig,
  ...
}:

{
  imports = [
    ./lib.nix
    ./base.nix
    ./gaming.nix
    ./rem-desktop
    ./rem-config.nix
    ./packages.nix
    ./agents.nix
    ./agent-sandbox.nix
  ];

  # Every home/ module reads the host's system config. lib.mkFlake passes it, and Home Manager
  # inside NixOS (the test VM's vmVariant) sets it by itself; without it, say so. Over standalone
  # Home Manager's own default (null, mkOptionDefault); a top-level assert would recurse.
  _module.args.osConfig = lib.mkDefault (throw ''
    rem's Home Manager modules need the host's NixOS config as the `osConfig` argument: build the
    user's repo with rem.lib.mkFlake, or pass it in extraSpecialArgs.'');

  # Standalone Home Manager does not run NixOS assertions; enforce os/default.nix's rem.paths
  # assertions here too so `nh home build` / `rem-switch-home` reject unsafe repo paths.
  assertions = osConfig.rem.paths.assertions;

  # Only light derivations are forced from home/ (no Qt, Hyprland or Quickshell evaluated).
  _module.args.ownPkgs = import ../pkgs {
    inherit pkgs;
    inputs = remInputs;
    inherit (osConfig.networking) hostName;
    inherit (osConfig.rem) user;
    repo = osConfig.rem.paths.resolved.userConfigNorm;
    remRepo = osConfig.rem.paths.resolved.remNorm;
  };
}
