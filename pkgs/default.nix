# The flake's own packages (rules: ./AGENTS.md). Imported by the os/ and home/ modules that
# install them; `hostName` is the host being built and `user` its user (rem.user).
{
  pkgs,
  inputs,
  hostName,
  user,
  repo ? "nixos-config",
  remRepo ? "rem",
}:

let
  # The Omarchy release nixarchy pins in its own flake.lock, the one its patches target.
  nixarchyLock = builtins.fromJSON (builtins.readFile "${inputs.nixarchy}/flake.lock");
  omarchyNode = nixarchyLock.nodes.${nixarchyLock.nodes.root.inputs.omarchy};
in
rec {
  # Omarchy's source (shell, scripts, Hyprland defaults) and its release tag without the "v"
  # (Omarchy's own `version` file lags behind).
  omarchySrc = builtins.fetchTree omarchyNode.locked;
  omarchyVersion = pkgs.lib.removePrefix "v" omarchyNode.original.ref;

  agent-guard = pkgs.callPackage ./agent-guard { };
  agent-sandbox = pkgs.callPackage ./agent-sandbox {
    inherit hostName user rem-cli;
    hostRepo = repo;
    hostRem = remRepo;
    inherit (inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}) antigravity-hub;
  };
  cachyos-settings = pkgs.callPackage ./cachyos-settings { src = inputs.cachyos-settings; };
  folio = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/folio.nix" { };
  omacalc = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omacalc.nix" { };
  omarchy-speedtest = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omarchy-speedtest.nix" { };
  omasnap = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omasnap.nix" { };
  omaview = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omaview.nix" { };
  omarchy = pkgs.callPackage ./omarchy {
    src = omarchySrc;
    version = omarchyVersion;
    nixarchy = inputs.nixarchy;
    inherit
      folio
      omasnap
      omaview
      omarchy-speedtest
      ;
  };
  omarchy-theme = pkgs.callPackage ./omarchy-theme {
    inherit omarchySrc omarchyVersion;
  };
  # rem's Omarchy shell plugins (validated), and `rem-plugins.plugin` to validate external ones.
  rem-plugins = pkgs.callPackage ./rem-plugins { inherit omarchySrc; };
  rem-cli = pkgs.callPackage ./rem-cli {
    inherit hostName user;
    defaultRepo = repo;
  };

  # T3 Code with only Claude Code and Antigravity's `agy` on its PATH (by default the package adds
  # Codex, Cursor Agent, Grok and OpenCode too). Only the wrappers are rebuilt locally; T3 itself
  # still comes from the cache. A runtime installed from T3's provider settings would take
  # precedence over this `agy`, so don't install it there.
  t3code =
    let
      agents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
    in
    agents.t3code.override {
      providerPackages = [
        agents.claude-code
        agents.antigravity-cli
      ];
    };
}
