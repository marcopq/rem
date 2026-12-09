# The user's own commands, all named rem-<name>. Each one is ./rem-<name>.sh (plain bash),
# built with writeShellApplication (shellcheck, strict mode, its dependencies on PATH); all are
# joined into this one package. To add one, write the script and add an entry to `commands`.
# `passthru.tests`: ./tests.
{
  lib,
  callPackage,
  symlinkJoin,
  writeShellApplication,
  coreutils,
  diffutils,
  findutils,
  git,
  jq,
  nh,
  # This host's name (homeConfigurations."marco@<hostName>").
  hostName,
  # Where home/agent-sandbox.nix mounts the user's repo inside the sandbox (it reads it from
  # here, passthru.hostRepoInside).
  hostRepoInside ? "/run/host/nixos-config",
}:

let
  # name: the command is rem-<name>. deps: packages put on its PATH (`nix` is the system's).
  # vars: Nix values the script needs, set as shell variables before its text.
  commands = [
    {
      name = "build";
      deps = [
        nh
        git
      ];
      vars = { inherit hostName hostRepoInside; };
    }
    {
      name = "sync";
      deps = [
        coreutils
        diffutils
        git
        jq
      ];
    }
    {
      name = "try";
      deps = [ ];
    }
    {
      name = "update";
      deps = [
        coreutils
        findutils
      ];
    }
  ];

  mkCommand =
    {
      name,
      deps,
      vars ? { },
    }:
    writeShellApplication {
      name = "rem-${name}";
      runtimeInputs = deps;
      text =
        lib.concatLines (lib.mapAttrsToList (n: v: "${n}=${lib.escapeShellArg v}") vars)
        + builtins.readFile ./rem-${name}.sh;
    };
  # rem-<name> by name.
  programs = lib.listToAttrs (map (c: lib.nameValuePair c.name (mkCommand c)) commands);
in
symlinkJoin {
  name = "rem-cli";
  paths = lib.attrValues programs;
  passthru = {
    inherit hostRepoInside;
    tests = callPackage ./tests {
      programs = [ programs.sync ];
    };
  };
  meta.description = "The user's own commands (rem-*)";
}
