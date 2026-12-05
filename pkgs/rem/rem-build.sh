# rem-build: format, check and build this host's system and home configs, without applying them.
# Usage: rem-build
# The config in $NH_FLAKE (the agent sandbox sets it), default ~/nixos-config.
cd "${NH_FLAKE:-$HOME/nixos-config}"
# In the agent sandbox, origin is the user's repo: say if it moved on since the last pull.
if [ -d "$hostRepoInside" ] && git fetch --quiet origin; then
  n=$(git rev-list --count HEAD..origin/main)
  if [ "$n" != 0 ]; then
    echo ">>> Note: the user's main has $n new commit(s); run 'git pull --rebase' to build on them."
  fi
fi
echo ">>> nix fmt" && nix fmt
echo ">>> nix flake check" && nix flake check
echo ">>> nh os build" && nh os build
# Named explicitly: the hostname inside the sandbox may differ.
echo ">>> nh home build" && nh home build -c "marco@$hostName"
