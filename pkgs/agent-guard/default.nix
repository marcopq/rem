# PreToolUse safety hook for Claude Code and Antigravity. `passthru.tests`: ./tests.
# extraSensitivePaths: folders under the home folder it also protects, besides ~/.ssh and the
# keyrings (os/agents.nix passes the browsers' data).
{
  lib,
  callPackage,
  writeShellApplication,
  jq,
  shfmt,
  gnugrep,
  coreutils,
  extraSensitivePaths ? [ ],
}:

let
  agent-guard = writeShellApplication {
    name = "agent-guard";
    runtimeInputs = [
      jq
      shfmt
      gnugrep
      coreutils
    ];
    excludeShellChecks = [ "SC2016" ];
    text =
      builtins.replaceStrings [ "@extraSensitivePaths@" ] [ (lib.escapeShellArgs extraSensitivePaths) ]
        (builtins.readFile ./agent-guard.sh);
    passthru.tests = callPackage ./tests { inherit agent-guard; };
  };
in
agent-guard
