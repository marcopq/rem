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
  canonicalize =
    raw:
    let
      noTilde = lib.removePrefix "~/" raw;
      isAbs = lib.hasPrefix "/" noTilde;
      base = if isAbs then noTilde else "${userHome}/${noTilde}";
      rawParts = lib.filter (x: x != "" && x != ".") (lib.splitString "/" base);
      resolved = "/" + lib.concatStringsSep "/" rawParts;
      relNorm =
        let
          parts = lib.filter (x: x != "" && x != ".") (lib.splitString "/" noTilde);
        in
        if isAbs then "/" + lib.concatStringsSep "/" parts else lib.concatStringsSep "/" parts;
    in
    {
      inherit resolved relNorm rawParts;
    };
  isPrefixOrEqual = a: b: a == b || lib.hasPrefix "${a}/" b;
  sandboxDir = "${userHome}/.local/share/agent-sandbox";
  cacheDir = "${userHome}/.cache";
  validatePath =
    name: raw:
    let
      c = canonicalize raw;
      allowedChars = builtins.match "[A-Za-z0-9._/~+-]+" raw != null;
      hasDotDot = builtins.elem ".." c.rawParts;
      badTarget =
        c.resolved == "/"
        || isPrefixOrEqual c.resolved userHome
        || isPrefixOrEqual sandboxDir c.resolved
        || isPrefixOrEqual c.resolved sandboxDir
        || isPrefixOrEqual cacheDir c.resolved;
    in
    {
      assertion = raw != "" && raw != "~" && allowedChars && !hasDotDot && c.relNorm != "" && !badTarget;
      message = "rem.paths.${name} (${raw}) must be a valid subdirectory path (not /, $HOME, an ancestor of $HOME or agent-sandbox, inside agent-sandbox or ~/.cache, or containing .. or unsafe characters).";
    };
  userCfgCanon = canonicalize config.rem.paths.userConfig;
  remCanon = canonicalize config.rem.paths.rem;
  pathsOverlap =
    isPrefixOrEqual userCfgCanon.resolved remCanon.resolved
    || isPrefixOrEqual remCanon.resolved userCfgCanon.resolved;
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
      };
      assertions = lib.mkOption {
        type = lib.types.listOf (lib.types.attrsOf lib.types.anything);
        internal = true;
        readOnly = true;
      };
    };
  };

  config = {
    rem.paths.resolved = {
      userConfig = userCfgCanon.resolved;
      rem = remCanon.resolved;
      userConfigNorm = userCfgCanon.relNorm;
      remNorm = remCanon.relNorm;
    };

    rem.paths.assertions = [
      (validatePath "userConfig" config.rem.paths.userConfig)
      (validatePath "rem" config.rem.paths.rem)
      {
        assertion = !pathsOverlap;
        message = "rem.paths.userConfig (${userCfgCanon.resolved}) and rem.paths.rem (${remCanon.resolved}) must not be equal or nested inside each other.";
      }
    ];

    assertions = config.rem.paths.assertions;

    warnings =
      lib.optional
        (config.programs.nh.flake != null && toString config.programs.nh.flake != userCfgCanon.resolved)
        "programs.nh.flake (${toString config.programs.nh.flake}) differs from rem.paths.userConfig (${userCfgCanon.resolved}); remove programs.nh.flake or align them.";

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
