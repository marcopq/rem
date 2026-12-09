# agent-sandbox's tests, one script per failure that really happened (each says which). They run
# in a bubblewrap root standing in for the host: the store, /bin, /etc, empty folders for the
# host paths the sandbox mounts, and a test repo where the sandbox finds the user's repo.
# `nix flake check` runs them (checks.x86_64-linux.agent-sandbox) when the package changes.
{
  runCommand,
  bubblewrap,
  coreutils,
  git,
  jq,
  # The package's programs the tests run.
  programs,
  hostRepoInside,
  agentHomeInBuild,
}:

runCommand "agent-sandbox-tests"
  {
    nativeBuildInputs = [
      bubblewrap
      coreutils
      git
      jq
    ]
    ++ programs;
    inherit agentHomeInBuild;
  }
  ''
    git init -q repo
    git -C repo -c user.name=test -c user.email=test@localhost commit -q --allow-empty -m test
    for test in ${./build-sandbox.sh} ${./screenshot.sh} ${./seed.sh}; do
      name=$(stripHash "$test")
      echo "test: $name"
      mkdir "$name"
      bwrap --unshare-user --dev /dev --proc /proc --tmpfs /tmp \
        --ro-bind /nix/store /nix/store --ro-bind /bin /bin --ro-bind /etc /etc \
        --bind "$TMPDIR" "$TMPDIR" \
        --dir /usr --dir /lib64 --dir /nix/var/nix/daemon-socket --dir /nix/var/nix/profiles \
        --ro-bind "$PWD/repo" ${hostRepoInside} \
        --chdir "$PWD/$name" -- bash "$test"
    done
    touch $out
  ''
