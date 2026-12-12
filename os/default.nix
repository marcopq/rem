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

let
  userHome = config.users.users.${config.rem.user}.home;
  stripTrailing =
    p:
    let
      s = lib.removeSuffix "/" p;
    in
    if s == p || s == "" then s else stripTrailing s;
  normalizePath =
    raw:
    let
      trimmed = stripTrailing raw;
      noTilde = lib.removePrefix "~/" trimmed;
    in
    lib.removePrefix "./" noTilde;
  resolvePath =
    raw:
    let
      norm = normalizePath raw;
    in
    if lib.hasPrefix "/" norm then norm else "${userHome}/${norm}";
  validatePath =
    name: raw:
    let
      norm = normalizePath raw;
      resolved = resolvePath raw;
      parts = lib.filter (x: x != "") (lib.splitString "/" resolved);
      badChars = builtins.match ".*[[:space:]?#%[:cntrl:]].*" raw != null;
      isAncestorOfHome = lib.hasPrefix "${resolved}/" "${userHome}/";
      inSandboxHome =
        resolved == "${userHome}/.local/share/agent-sandbox"
        || lib.hasPrefix "${userHome}/.local/share/agent-sandbox/" resolved;
    in
    {
      assertion =
        norm != ""
        && norm != "~"
        && norm != "."
        && !badChars
        && !(builtins.elem ".." parts)
        && resolved != "/"
        && resolved != userHome
        && !isAncestorOfHome
        && !inSandboxHome;
      message = "rem.paths.${name} (${raw}) must be a valid subdirectory path (not /, $HOME, an ancestor of $HOME, inside agent-sandbox, or containing .., whitespace, or URI characters).";
    };
in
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

  options.rem = {
    user = lib.mkOption {
      type = lib.types.nonEmptyStr;
      description = "The user the desktop is for: the login screen offers them, and policies name them.";
    };
    paths = {
      userConfig = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "nixos-config";
        description = "Path to the user's NixOS config repo (relative to $HOME, or absolute).";
      };
      rem = lib.mkOption {
        type = lib.types.nonEmptyStr;
        default = "rem";
        description = "Path to the user's optional rem distro checkout (relative to $HOME, or absolute).";
      };
      resolved = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        internal = true;
        readOnly = true;
        default = {
          userConfig = resolvePath config.rem.paths.userConfig;
          rem = resolvePath config.rem.paths.rem;
          userConfigNorm = normalizePath config.rem.paths.userConfig;
          remNorm = normalizePath config.rem.paths.rem;
        };
      };
    };
  };

  config = {
    assertions = [
      (validatePath "userConfig" config.rem.paths.userConfig)
      (validatePath "rem" config.rem.paths.rem)
    ];

    _module.args.ownPkgs = import ../pkgs {
      inherit pkgs;
      inputs = remInputs;
      inherit (config.networking) hostName;
      inherit (config.rem) user;
      repo = config.rem.paths.resolved.userConfigNorm;
      remRepo = config.rem.paths.resolved.remNorm;
    };
  };
}
