# PreToolUse safety hook for Claude Code and Antigravity.
{
  writeShellApplication,
  jq,
  shfmt,
  gnugrep,
  coreutils,
}:

writeShellApplication {
  name = "agent-guard";
  runtimeInputs = [
    jq
    shfmt
    gnugrep
    coreutils
  ];
  excludeShellChecks = [ "SC2016" ];
  text = builtins.readFile ./agent-guard.sh;
}
