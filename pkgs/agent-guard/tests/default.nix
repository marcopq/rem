# agent-guard's tests: ./commands, the decisions it must keep, one per failure that really
# happened (each says which). `nix flake check` runs them (checks.x86_64-linux.agent-guard) when
# they or agent-guard change.
{
  runCommand,
  jq,
  agent-guard,
}:

runCommand "agent-guard-tests"
  {
    nativeBuildInputs = [
      jq
      agent-guard
    ];
  }
  ''
    bash ${./commands.sh} ${./commands}
    touch $out
  ''
