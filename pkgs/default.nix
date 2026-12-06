# The flake's own packages (rules: ./AGENTS.md). Imported by the os/ and home/ modules that
# install them; `hostName` is the host being built.
{
  pkgs,
  inputs,
  hostName,
}:

rec {
  agent-guard = pkgs.callPackage ./agent-guard { };
  folio = pkgs.callPackage ./folio { };
  omasnap = pkgs.callPackage ./omasnap { };
  omarchy = pkgs.callPackage ./omarchy {
    src = inputs.omarchy;
    inherit folio omasnap;
  };
  rem = pkgs.callPackage ./rem { inherit hostName; };
}
