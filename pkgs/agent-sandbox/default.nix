# The coding agents' bubblewrap sandbox: its programs, joined into one package. What the sandbox
# allows (mounts, D-Bus calls, hyprctl queries, PATH, files for the seed) is not built in: it is a
# JSON file home/agent-sandbox.nix writes and passes with `agent-sandbox --config <file>`.
# Host side: agent-sandbox, rem-apply-ui (the rem-apply user service), agent-vmd (the agent-vm
# user service) and the helpers they start. `passthru.inside`: the commands for the sandbox's PATH
# (rem-apply, rem-vm-*, screenshot, agent-sandbox-seed, antigravity, a systemctl that works there).
# `passthru.tests`: ./tests.
{
  lib,
  callPackage,
  stdenv,
  symlinkJoin,
  writeShellApplication,
  writers,
  bash,
  bubblewrap,
  coreutils,
  gawk,
  git,
  gnugrep,
  gnused,
  grim,
  jq,
  libnotify,
  nix,
  openssh,
  pkg-config,
  python3,
  systemd,
  util-linux,
  wayland,
  wayland-protocols,
  wayland-scanner,
  xdg-dbus-proxy,
  zed-editor,
  rem-cli,
  # Antigravity Desktop (llm-agents), run inside the sandbox by its `antigravity` wrapper.
  antigravity-hub,
  # This host's name and its user (nixosConfigurations.<hostName>,
  # homeConfigurations."<user>@<hostName>").
  hostName,
  user,
  # Paths to the user's NixOS config repo and optional rem checkout on the host
  # (relative to $HOME, or absolute).
  hostRepo ? "nixos-config",
  hostRem ? "rem",
}:

let
  # Where agent-sandbox mounts the user's repo and rem checkout (the agent clones' origins);
  # rem-cli's commands look for them there.
  inherit (rem-cli) hostRepoInside hostRemInside;
  # Where the build sandbox mounts the agent's home (read-only), and the agent's config clone there.
  agentHomeInBuild = "/run/agent-home";
  agentRepoInBuild = "${agentHomeInBuild}/nixos-config";
  applyUnitPath = "/org/freedesktop/systemd1/unit/rem_2dapply_2eservice";

  # A bash script ./<name>.sh with its dependencies on PATH; vars: Nix values set as shell
  # variables before its text.
  script =
    {
      name,
      deps,
      vars ? { },
      hostRepos ? false,
      excludeShellChecks ? [ ],
    }:
    writeShellApplication {
      inherit name excludeShellChecks;
      runtimeInputs = deps;
      text =
        lib.concatLines (lib.mapAttrsToList (n: v: "${n}=${lib.escapeShellArg v}") vars)
        + lib.optionalString hostRepos (builtins.readFile ./lib/host-repos.sh)
        + builtins.readFile ./${name}.sh;
    };
  # E501: comments and docs use the repo's 100-column lines.
  python =
    name: writers.writePython3Bin name { flakeIgnore = [ "E501" ]; } (builtins.readFile ./${name}.py);

  # Makes the sandbox's Wayland socket (C: libwayland and the protocol's generated code).
  wlSecurityContext = stdenv.mkDerivation {
    name = "wl-security-context";
    src = ./wl-security-context.c;
    dontUnpack = true;
    nativeBuildInputs = [
      pkg-config
      wayland-scanner
    ];
    buildInputs = [ wayland ];
    buildPhase = ''
      xml=${wayland-protocols}/share/wayland-protocols/staging/security-context/security-context-v1.xml
      wayland-scanner client-header "$xml" security-context-v1-client-protocol.h
      wayland-scanner private-code "$xml" security-context-v1-protocol.c
      $CC -O2 -Wall -Werror -I. -o wl-security-context "$src" security-context-v1-protocol.c \
        $(pkg-config --cflags --libs wayland-client)
    '';
    installPhase = "install -Dm755 wl-security-context $out/bin/wl-security-context";
    meta.mainProgram = "wl-security-context";
  };

  hyprctlReadonly = python "hyprctl-readonly";
  screenshotd = python "agent-screenshotd";
  vmd = python "agent-vmd";

  mkAgentSandbox =
    {
      repo ? hostRepo,
      rem ? hostRem,
    }:
    script {
      name = "agent-sandbox";
      hostRepos = true;
      deps = [
        bubblewrap
        xdg-dbus-proxy
        coreutils
        gnused
        git
        jq
        # agent-screenshotd's commands
        grim
        libnotify
      ];
      vars = {
        hostRepo = repo;
        hostRem = rem;
        inherit
          hostRepoInside
          hostRemInside
          agentHomeInBuild
          applyUnitPath
          ;
        hyprctlReadonly = lib.getExe hyprctlReadonly;
        screenshotd = lib.getExe screenshotd;
        wlSecurityContext = lib.getExe wlSecurityContext;
      };
    };

  agentSandbox = mkAgentSandbox { };

  applySwitch = script {
    name = "rem-apply-switch";
    deps = [
      systemd
      bash
    ];
    excludeShellChecks = [ "SC2016" ]; # the inner script expands its own arguments
  };

  applyUi = script {
    name = "rem-apply-ui";
    hostRepos = true;
    deps = [
      git
      coreutils
      gnused
      gnugrep
      gawk
      systemd
      nix
      libnotify
      jq
    ];
    vars = {
      inherit
        hostName
        user
        hostRepo
        hostRem
        agentHomeInBuild
        ;
      agentSandbox = lib.getExe agentSandbox;
      applySwitch = lib.getExe applySwitch;
      zeditor = "${zed-editor}/bin/zeditor";
      bash = lib.getExe bash;
    };
    excludeShellChecks = [
      "SC2024" # the log is the user's, written by the user
      "SC2016" # the error notification's script expands its own arguments
    ];
  };

  seed = script {
    name = "agent-sandbox-seed";
    deps = [
      jq
      coreutils
      git
      util-linux
    ];
    vars = { inherit hostRepoInside hostRemInside; };
  };
  screenshot = python "screenshot";
  vmStart = python "rem-vm-start";
  vmStop = python "rem-vm-stop";
  vmScreenshot = python "rem-vm-screenshot";
  vmRun = script {
    name = "rem-vm-run";
    deps = [
      coreutils
      openssh
      python3
    ];
  };
  vmOpen = script {
    name = "rem-vm-open";
    deps = [ ];
  };

  inside = symlinkJoin {
    name = "agent-sandbox-inside";
    paths = [
      (script {
        name = "rem-apply";
        deps = [
          systemd
          git
          coreutils
        ];
        vars = { inherit applyUnitPath hostRemInside; };
      })
      seed
      screenshot
      vmStart
      vmStop
      vmScreenshot
      vmRun
      vmOpen
      (script {
        name = "systemctl";
        deps = [ coreutils ];
      })
      (script {
        name = "antigravity";
        deps = [ coreutils ];
        vars.antigravityHub = lib.getExe antigravity-hub;
      })
    ];
  };

  tests = callPackage ./tests {
    inherit hostRepoInside agentRepoInBuild;
    agentSandboxNested = lib.getExe (mkAgentSandbox {
      repo = "repos/nixos-config";
      rem = "repos/rem";
    });
    programs = [
      agentSandbox
      screenshotd
      vmd
      seed
      vmStart
      vmStop
      vmScreenshot
      vmRun
      vmOpen
    ];
  };
in
symlinkJoin {
  name = "agent-sandbox";
  paths = [
    agentSandbox
    applyUi
    applySwitch
    hyprctlReadonly
    screenshotd
    vmd
  ];
  passthru = { inherit inside antigravity-hub tests; };
  meta.description = "The coding agents' bubblewrap sandbox";
  meta.mainProgram = "agent-sandbox";
}
