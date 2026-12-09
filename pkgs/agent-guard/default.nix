# PreToolUse safety hook for Claude Code and Antigravity. `passthru.tests`: ./tests.
{
  callPackage,
  writeShellApplication,
  jq,
  shfmt,
  gnugrep,
  coreutils,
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
    text = builtins.readFile ./agent-guard.sh;
    passthru.tests = callPackage ./tests { inherit agent-guard; };
  };
in
agent-guard
