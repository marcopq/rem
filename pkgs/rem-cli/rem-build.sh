# rem-build: format, check and build this host's system and home configs, without applying them.
# Usage: rem-build
# Builds the user's repo with the rem its flake.lock pins, or with $REM_REPO's checkout
# (lib/repos.sh); then that checkout is formatted and checked too. Set by default.nix: $hostName, $user,
# $hostRepoInside, $hostRemInside.

# In the agent sandbox, each clone's origin is the user's repo: say if it moved on since the last
# pull.
behind() {
  local n
  if [ -d "$2" ] && [ -e "$1/.git" ] && git -C "$1" fetch --quiet origin &&
    git -C "$1" rev-parse --verify --quiet origin/main >/dev/null; then
    n=$(git -C "$1" rev-list --count HEAD..origin/main)
    if [ "$n" != 0 ]; then
      echo ">>> Note: the user's main in $1 has $n new commit(s); run 'git pull --rebase' there."
    fi
  fi
}
behind "$repo" "$hostRepoInside"
behind "$rem_repo" "$hostRemInside"

if [ ${#override[@]} != 0 ]; then
  echo ">>> rem: nix fmt" && (cd "$rem_repo" && nix fmt)
  echo ">>> rem: nix flake check" && (cd "$rem_repo" && nix flake check)
fi
echo ">>> nix fmt" && nix fmt
echo ">>> nix flake check" && nix flake check "${override[@]}"
# Named explicitly: the hostname inside the sandbox may differ.
echo ">>> nh os build" && nh os build -H "$hostName" "${override[@]}"
echo ">>> nh home build" && nh home build -c "$user@$hostName" "${override[@]}"
