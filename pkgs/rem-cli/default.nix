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
  # This host's name and its user (homeConfigurations."<user>@<hostName>").
  hostName,
  user,
  # Where home/agent-sandbox.nix mounts the user's repo and the rem checkout inside the sandbox
  # (it reads them from here, passthru).
  hostRepoInside ? "/run/host/nixos-config",
  hostRemInside ? "/run/host/rem",
}:

let
  # name: the command is rem-<name>. deps: packages put on its PATH (`nix` is the system's).
  # vars: Nix values the script needs, set as shell variables before its text. repos: starts with
  # ./lib/repos.sh (in the user's repo; with $REM_REPO's rem checkout when it is set).
  commands = [
    {
      name = "build";
      deps = [
        coreutils
        nh
        git
        jq
      ];
      vars = {
        inherit
          hostName
          user
          hostRepoInside
          hostRemInside
          ;
      };
      repos = true;
    }
    {
      name = "switch";
      deps = [
        coreutils
        nh
        git
        jq
      ];
      vars = { inherit hostName user; };
      repos = true;
    }
    {
      name = "switch-boot";
      deps = [
        coreutils
        nh
        git
        jq
      ];
      vars = { inherit hostName user; };
      repos = true;
    }
    {
      name = "switch-home";
      deps = [
        coreutils
        nh
        git
        jq
        # When the system is older than the repo's, it sets it for the next boot with
        # rem-switch-boot first.
        programs.switch-boot
      ];
      vars = { inherit hostName user; };
      repos = true;
    }
    {
      name = "config-sync";
      deps = [
        coreutils
        diffutils
        jq
      ];
    }
    {
      name = "config-restore";
      deps = [
        coreutils
        jq
      ];
    }
    {
      name = "pkg-add";
      deps = [
        coreutils
        git
        jq
        # It applies with rem-switch-home.
        programs.switch-home
      ];
    }
    {
      name = "pkg-drop";
      deps = [
        coreutils
        git
        jq
        programs.switch-home
      ];
      vars = { inherit hostName; };
    }
    {
      name = "try";
      deps = [ ];
    }
    {
      name = "update";
      deps = [
        coreutils
        diffutils
        findutils
        git
        jq
        # rem-update builds with rem-build, then applies with rem-switch-boot (or only
        # rem-switch-home).
        programs.build
        programs.switch-boot
        programs.switch-home
      ];
      vars = { inherit hostName user; };
    }
  ];

  mkCommand =
    {
      name,
      deps,
      vars ? { },
      repos ? false,
    }:
    writeShellApplication {
      name = "rem-${name}";
      runtimeInputs = deps;
      text =
        # Always quoted: shellcheck reads some unquoted values as a command's output assigned
        # (SC2209).
        lib.concatLines (
          lib.mapAttrsToList (n: v: "${n}='${lib.replaceStrings [ "'" ] [ "'\\''" ] v}'") vars
        )
        + lib.optionalString repos (builtins.readFile ./lib/repos.sh)
        + builtins.readFile ./rem-${name}.sh;
    };
  # rem-<name> by name.
  programs = lib.listToAttrs (map (c: lib.nameValuePair c.name (mkCommand c)) commands);
in
symlinkJoin {
  name = "rem-cli";
  paths = lib.attrValues programs;
  passthru = {
    inherit hostRepoInside hostRemInside;
    tests = callPackage ./tests {
      programs = [
        programs.config-sync
        programs.config-restore
      ];
    };
  };
  meta.description = "The user's own commands (rem-*)";
}
