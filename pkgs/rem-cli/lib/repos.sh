# Prepended (by default.nix) to the rem-* commands that build the user's repo. Goes to the user's
# repo ($NH_FLAKE, default ~/nixos-config) and sets $override: empty, so the repo builds the rem its
# flake.lock pins (the published one, as plain `nh` does), unless $REM_REPO names a rem checkout
# to build with instead (development: `REM_REPO=~/rem rem-build`). That checkout must contain the
# pinned rem: an older one would quietly undo published changes (rem's CI publishes new locks).
repo=${NH_FLAKE:-$HOME/nixos-config}
rem_repo=""
if [ -n "${REM_REPO:-}" ]; then
  # Absolute before the cd below, so REM_REPO=. names the folder it was run from.
  if ! rem_repo=$(realpath -e -- "$REM_REPO" 2>/dev/null) || [ ! -e "$rem_repo/.git" ]; then
    echo "rem: REM_REPO=$REM_REPO is not a git checkout of rem." >&2
    exit 1
  fi
  # Absolute for the rem-* this one runs too (rem-switch-home may run rem-switch-boot).
  export REM_REPO=$rem_repo
fi
cd "$repo"
export NH_FLAKE=$PWD
override=()
if [ -n "$rem_repo" ]; then
  locked=""
  if [ -f flake.lock ]; then locked=$(jq -r '.nodes.rem.locked.rev // empty' flake.lock); fi
  if [ -n "$locked" ] && ! git -C "$rem_repo" merge-base --is-ancestor "$locked" HEAD 2>/dev/null; then
    echo "rem: $rem_repo does not contain the rem your flake.lock pins ($locked): fetch and rebase" \
      "it onto the published rem first (git pull --rebase)." >&2
    exit 1
  fi
  override=(--override-input rem "git+file://$rem_repo")
  echo ">>> Building with the rem in $rem_repo (new files there need 'git add')."
fi
