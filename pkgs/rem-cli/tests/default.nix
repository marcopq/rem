# rem-cli's tests: ./*.sh, one script per command, each check for a failure that really happened
# (each says which). `nix flake check` runs them (checks.x86_64-linux.rem-cli) when they or the
# commands they test change.
{
  runCommand,
  jq,
  python3,
  # The commands the tests run.
  programs,
}:

runCommand "rem-cli-tests"
  {
    nativeBuildInputs = [
      jq
      python3
    ]
    ++ programs;
    repoPathLib = ../lib/repo-path.sh;
  }
  ''
    for test in ${./.}/*.sh; do
      name=$(basename "$test")
      echo "test: $name"
      mkdir "$name"
      (cd "$name" && bash "$test")
    done
    touch $out
  ''
