# Prepended (by default.nix) to the rem-* commands that build the user's repo. Goes to the user's
# repo ($NH_FLAKE, default ~/nixos-config) and sets $override: the flags that build it with the rem
# checkout ($REM_REPO, default ~/rem; empty: never) when that checkout is not the rem the repo's
# flake.lock pins (commits not published yet, or uncommitted changes). Plain `nh` has no such flags: it builds the
# published rem, undoing unpublished work, so changes are built and applied only with rem-*.
repo=${NH_FLAKE:-$HOME/nixos-config}
rem_repo=${REM_REPO-$HOME/rem}
export NH_FLAKE=$repo
cd "$repo"
override=()
if [ -n "$rem_repo" ] && [ -e "$rem_repo/.git" ]; then
  locked=""
  if [ -f flake.lock ]; then locked=$(jq -r '.nodes.rem.locked.rev // empty' flake.lock); fi
  head=$(git -C "$rem_repo" rev-parse HEAD)
  if [ "$head" != "$locked" ] || [ -n "$(git -C "$rem_repo" status --porcelain)" ]; then
    # Building an older rem than the pinned one would quietly undo published changes.
    if [ -n "$locked" ] && ! git -C "$rem_repo" merge-base --is-ancestor "$locked" HEAD 2>/dev/null; then
      echo "rem: $rem_repo does not contain the rem flake.lock pins ($locked): pull it first." >&2
      exit 1
    fi
    override=(--override-input rem "git+file://$rem_repo")
    echo ">>> Using the unpublished rem in $rem_repo (new files there need 'git add')."
  fi
fi
