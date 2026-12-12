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
  openssh,
  python3,
  util-linux,
  # This host's name and its user (homeConfigurations."<user>@<hostName>").
  hostName,
  user,
  # Default path to the user's NixOS config repo (relative to $HOME, or absolute).
  defaultRepo ? "nixos-config",
  # Where home/agent-sandbox.nix mounts the user's repo and the rem checkout inside the sandbox
  # (it reads them from here, passthru).
  hostRepoInside ? "/run/host/nixos-config",
  hostRemInside ? "/run/host/rem",
}:

let
  vmPort = "2223";
  vmMinMemMiB = "8192";

  # name: the command is rem-<name>. deps: packages put on its PATH (`nix`, `nix-store`,
  # `systemctl`, `systemd-run` are the system's). vars: Nix values the script needs, set as shell
  # variables before its text. needRepo: prepends ./lib/repo-path.sh (resolves $repo from $NH_FLAKE
  # or $defaultRepo). repos: implies needRepo and prepends ./lib/repos.sh (cd into $repo; with
  # $REM_REPO's rem checkout when it is set). vmLaunch: appends ./lib/vm-launch.sh (shared by
  # rem-vm-start and rem-vm-open).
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
      needRepo = true;
    }
    {
      name = "config-restore";
      deps = [
        coreutils
        jq
      ];
      needRepo = true;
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
      needRepo = true;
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
      needRepo = true;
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
      needRepo = true;
    }
    {
      name = "vm-run";
      deps = [
        coreutils
        openssh
      ];
      vars = { inherit vmPort; };
    }
    {
      name = "vm-stop";
      deps = [
        coreutils
        programs.vm-run
      ];
    }
    {
      name = "vm-start";
      deps = [
        coreutils
        git
        jq
        openssh
        util-linux
        programs.vm-run
      ];
      vars = {
        inherit hostName vmPort vmMinMemMiB;
        headless = "1";
      };
      repos = true;
      vmLaunch = true;
    }
    {
      name = "vm-open";
      deps = [
        coreutils
        git
        jq
        openssh
        util-linux
      ];
      vars = {
        inherit hostName vmPort vmMinMemMiB;
        headless = "0";
      };
      repos = true;
      vmLaunch = true;
    }
    {
      name = "vm-apply";
      deps = [
        coreutils
        git
        jq
      ];
      vars = {
        inherit hostName;
        fallbackVmRun = "${programs.vm-run}/bin";
      };
      repos = true;
    }
    {
      name = "vm-screenshot";
      deps = [
        coreutils
        python3
      ];
    }
  ];

  mkCommand =
    {
      name,
      deps,
      vars ? { },
      repos ? false,
      needRepo ? repos,
      vmLaunch ? false,
    }:
    let
      allVars = vars // lib.optionalAttrs needRepo { inherit defaultRepo; };
    in
    writeShellApplication {
      name = "rem-${name}";
      runtimeInputs = deps;
      text =
        # Always quoted: shellcheck reads some unquoted values as a command's output assigned
        # (SC2209).
        lib.concatLines (
          lib.mapAttrsToList (n: v: "${n}='${lib.replaceStrings [ "'" ] [ "'\\''" ] v}'") allVars
        )
        + lib.optionalString needRepo (builtins.readFile ./lib/repo-path.sh)
        + lib.optionalString repos (builtins.readFile ./lib/repos.sh)
        + builtins.readFile ./rem-${name}.sh
        + lib.optionalString vmLaunch (builtins.readFile ./lib/vm-launch.sh);
    };
  # rem-<name> by name.
  programs = lib.listToAttrs (map (c: lib.nameValuePair c.name (mkCommand c)) commands);
in
symlinkJoin {
  name = "rem-cli";
  paths = lib.attrValues programs;
  passthru = {
    inherit hostRepoInside hostRemInside vmPort;
    tests = callPackage ./tests {
      programs = [
        programs.config-sync
        programs.config-restore
        programs.vm-apply
        programs.vm-run
        programs.vm-stop
        programs.vm-screenshot
      ];
    };
  };
  meta.description = "The user's own commands (rem-*)";
}
