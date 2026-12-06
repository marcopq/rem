# The flake's own packages (rules: ./AGENTS.md). Imported by the os/ and home/ modules that
# install them; `hostName` is the host being built.
{
  pkgs,
  inputs,
  hostName,
}:

rec {
  agent-guard = pkgs.callPackage ./agent-guard { };
  folio = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/folio.nix" { };
  omacalc = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omacalc.nix" { };
  omarchy-speedtest = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omarchy-speedtest.nix" { };
  omasnap = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omasnap.nix" { };
  omaview = pkgs.callPackage "${inputs.nixarchy}/pkgs/apps/omaview.nix" { };
  omarchy = pkgs.callPackage ./omarchy {
    src = inputs.omarchy;
    nixarchy = inputs.nixarchy;
    inherit
      folio
      omasnap
      omaview
      omarchy-speedtest
      ;
  };
  omarchy-theme = pkgs.callPackage ./omarchy-theme {
    omarchySrc = inputs.omarchy;
  };
  rem = pkgs.callPackage ./rem { inherit hostName; };
}
