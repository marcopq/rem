# The flake's own packages (rules: ./AGENTS.md). Imported by the os/ and home/ modules that
# install them; `hostName` is the host being built.
{
  pkgs,
  inputs,
  hostName,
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
  rem-cli = pkgs.callPackage ./rem-cli { inherit hostName; };
}
