# rem-update: update the flake inputs, report Omarchy patches nixarchy added or removed, and build.
# Usage: rem-update
# Applies nothing: once it succeeds, `nh os switch` and then `nh home switch` apply the update.
cd "${NH_FLAKE:-$HOME/nixos-config}"

nixarchy_path() {
  nix eval --raw --impure --expr "(builtins.getFlake \"git+file://$PWD\").inputs.nixarchy.outPath"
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
fi

rem-build
