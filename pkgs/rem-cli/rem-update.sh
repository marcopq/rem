# rem-update: update the user's repo to the latest published rem (and its other inputs), show what
# rem changed in the defaults of the desktop files the user keeps own copies of, build, and commit
# flake.lock.
# Usage: rem-update
# Never changes the user's copies (user/config/). Applies nothing: once it succeeds, `rem-switch`
# applies the update. The repo is $NH_FLAKE, default ~/nixos-config.
cd "${NH_FLAKE:-$HOME/nixos-config}"
if ! git diff --quiet HEAD -- flake.lock; then
  echo "rem-update: flake.lock has uncommitted changes; commit or drop them first." >&2
  exit 1
fi

rem_path() {
  nix eval --raw --impure --expr "(builtins.getFlake \"git+file://$PWD\").inputs.rem.outPath"
}

old=$(rem_path)
echo ">>> nix flake update" && nix flake update
new=$(rem_path)

if [ "$old" != "$new" ] && [ -d user/config ]; then
  changed=0
  while IFS= read -r -d '' copy; do
    rel=${copy#user/config/}
    a=$old/home/config/$rel
    b=$new/home/config/$rel
    [ -e "$a" ] || [ -e "$b" ] || continue
    [ -e "$a" ] || a=/dev/null
    [ -e "$b" ] || b=/dev/null
    cmp -s "$a" "$b" && continue
    echo ">>> rem changed its default for ~/.config/$rel (you keep your own copy, $copy):"
    diff -u --label "rem, before" --label "rem, now" "$a" "$b" || [ $? = 1 ]
    changed=1
  done < <(find user/config -type f -print0 | sort -z)
  if [ "$changed" = 1 ]; then
    echo ">>> Your copies were not changed: take what you want into them (or make the change on"
    echo ">>> the desktop, then rem-config-sync)."
  fi
fi

# The published rem it is about to commit, not the ~/rem checkout.
REM_REPO="" rem-build

if ! git diff --quiet HEAD -- flake.lock; then
  rev=$(jq -r '.nodes.rem.locked.rev // "" | .[:7]' flake.lock)
  git commit --quiet -m "Update rem${rev:+ to $rev}" -- flake.lock
  echo ">>> Committed flake.lock${rev:+ (rem $rev)}."
fi
