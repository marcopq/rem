# rem-update: update the flake inputs, report Omarchy patches nixarchy added or removed, take
# Omarchy's changes into the saved copies of the desktop files (rem-sync upstream), and build.
# Usage: rem-update
# Applies nothing to the system or the desktop: once it succeeds, `nh os switch` and then
# `nh home switch` apply the update, and `rem-sync restore` the merged desktop files. Commit those
# files with flake.lock, so reverting the update reverts them too.
cd "${NH_FLAKE:-$HOME/nixos-config}"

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
    rem-sync upstream "$old_omarchy" "$new_omarchy" ||
      echo ">>> rem-sync upstream needs attention (see above)"
  fi
fi

rem-build
