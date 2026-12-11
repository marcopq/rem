#!/usr/bin/env bash
# bump-upstream: rem's own maintenance, not installed for users. Updates rem's flake inputs,
# reports the Omarchy patches nixarchy added or removed, merges Omarchy's changes into rem's
# defaults of the desktop's files (home/config/), and builds the user's repo with this checkout.
# Usage: scripts/bump-upstream.sh
# Applies nothing: once it succeeds, `REM_REPO=~/rem rem-switch` applies it. Commit flake.lock and home/config/
# together, so reverting the update reverts them too; users get them with rem-update.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

nixarchy_path() {
  nix eval --raw --impure --expr "(builtins.getFlake \"git+file://$PWD\").inputs.nixarchy.outPath"
}
# The Omarchy release a nixarchy pins in its flake.lock, as pkgs/default.nix takes it.
omarchy_path() {
  nix eval --raw --impure --expr "
    let lock = builtins.fromJSON (builtins.readFile \"$1/flake.lock\");
    in (builtins.fetchTree lock.nodes.\${lock.nodes.root.inputs.omarchy}.locked).outPath"
}
# nixarchy's patches for Omarchy and Quickshell (pkgs/omarchy uses some of them).
patches() {
  (cd "$1/pkgs" && find omarchy quickshell -maxdepth 1 -name '*.patch' | sort)
}

# Takes Omarchy's changes between two releases ($1, $2) into rem's defaults that started as
# Omarchy's files: the same path under Omarchy's config/. Text is merged with git merge-file,
# JSON only shown.
merge_omarchy() {
  local old=$1 new=$2 default rel up rc status=0
  while IFS= read -r -d '' default; do
    rel=${default#home/config/}
    up=config/$rel
    if [ ! -e "$new/$up" ]; then
      [ ! -e "$old/$up" ] || echo ">>> Omarchy no longer has $up; $default stays as it is"
      continue
    fi
    if [ ! -e "$old/$up" ]; then
      echo ">>> $up is new in this Omarchy release; compare it with $default by hand" && continue
    fi
    cmp -s "$old/$up" "$new/$up" && continue
    echo ">>> Omarchy changed $up, the original of $default:"
    case $default in
      *.json)
        diff -u --label "old $up" --label "new $up" \
          <(jq -S . "$old/$up") <(jq -S . "$new/$up") || [ $? = 1 ]
        echo ">>> Not merged (JSON): edit $default by hand."
        ;;
      *)
        diff -u --label "old $up" --label "new $up" "$old/$up" "$new/$up" || [ $? = 1 ]
        # Exit status: 0 merged, 1-127 the number of conflicts (marked in the file), more an error.
        rc=0
        git merge-file -L "$default" -L "Omarchy, old" -L "Omarchy, new" \
          "$default" "$old/$up" "$new/$up" || rc=$?
        if [ "$rc" = 0 ]; then
          echo ">>> Merged into $default."
        elif [ "$rc" -le 127 ]; then
          echo ">>> Merged into $default with $rc conflict(s): resolve the <<<<<<< marks there."
          status=1
        else
          echo "bump-upstream: could not merge into $default" >&2 && status=1
        fi
        ;;
    esac
  done < <(find home/config -type f -print0 | sort -z)
  return $status
}

old=$(nixarchy_path)
echo ">>> nix flake update" && nix flake update
new=$(nixarchy_path)

if [ "$old" != "$new" ]; then
  added=$(comm -13 <(patches "$old") <(patches "$new"))
  removed=$(comm -23 <(patches "$old") <(patches "$new"))
  if [ -n "$added" ]; then
    echo ">>> nixarchy added these patches (review them; add useful ones to pkgs/omarchy):"
    echo "$added"
  fi
  if [ -n "$removed" ]; then
    echo ">>> nixarchy removed these patches (if pkgs/omarchy uses one, drop its line):"
    echo "$removed"
  fi
  old_omarchy=$(omarchy_path "$old")
  new_omarchy=$(omarchy_path "$new")
  if [ "$old_omarchy" != "$new_omarchy" ]; then
    if ! merge_omarchy "$old_omarchy" "$new_omarchy"; then
      echo ">>> The merge into home/config/ needs attention (see above): fix it, review it with"
      echo ">>> 'git diff', then run 'REM_REPO=$PWD rem-build'."
      exit 1
    fi
  fi
fi

REM_REPO=$PWD rem-build
