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
  # vars: Nix values the script needs, set as shell variables before its text.
  # name: the command is rem-<name>. deps: packages put on its PATH (`nix` is the system's).
  # vars: Nix values the script needs, set as shell variables before its text. script: the
  # ./rem-<script>.sh it runs, when several commands share one (default: its name). repos: starts
  # with ./lib/repos.sh (in the user's repo, with the rem checkout when it has unpublished changes).
  commands = [
    {
      name = "build";
      deps = [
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
        nh
        git
        jq
      ];
      vars = { inherit hostName user; };
      repos = true;
    }
  ]
  ++
    map
      (action: {
        name = "sync-${action}";
        script = "sync";
        deps = [
          coreutils
          diffutils
          jq
        ];
        vars = { inherit action; };
      })
      [
        "diff"
        "save"
        "restore"
      ]
  ++ [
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
      ];
    }
  ];

  mkCommand =
    {
      name,
      deps,
      vars ? { },
      script ? name,
      repos ? false,
    }:
    writeShellApplication {
      name = "rem-${name}";
      runtimeInputs = deps;
      text =
        # Always quoted: shellcheck reads `action=diff` as a command's output assigned (SC2209).
        lib.concatLines (
          lib.mapAttrsToList (n: v: "${n}='${lib.replaceStrings [ "'" ] [ "'\\''" ] v}'") vars
        )
        + lib.optionalString repos (builtins.readFile ./lib/repos.sh)
        + builtins.readFile ./rem-${script}.sh;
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
        programs.sync-diff
        programs.sync-save
        programs.sync-restore
      ];
    };
  };
  meta.description = "The user's own commands (rem-*)";
}
