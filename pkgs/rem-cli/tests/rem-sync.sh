# rem-sync with a test repo and a test desktop (its file list, as home/rem-sync.nix writes it).
set -euo pipefail
unset XDG_CONFIG_HOME
export HOME=$PWD/home NH_FLAKE=$PWD/repo
app=$HOME/.config/app
# Fresh state: a JSON file and a text file whose original is Omarchy's b.ini, both saved.
reset() {
  rm -rf "$HOME" "$NH_FLAKE"
  mkdir -p "$HOME/.config/rem" "$NH_FLAKE/saved" "$app"
  printf '%s\t%s\t-\t-\n%s\t%s\t-\t%s\n' .config/app/a.json saved/a.json \
    .config/app/b.ini saved/b.ini b.ini >"$HOME/.config/rem/sync-files"
  echo '{"k": 1}' >"$NH_FLAKE/saved/a.json"
  printf 'x=1\ny=2\nz=3\n' >"$NH_FLAKE/saved/b.ini"
}
fail() { echo "$1" >&2 && exit 1; }

# restore puts the saved copies back when the desktop's file is broken or missing, the case it is
# most needed for. It once left both as they were.
reset
echo 'not json' >"$app/a.json"
rem-sync restore || fail "restore refused the broken or missing files"
[ "$(jq -c . "$app/a.json")" = '{"k":1}' ] || fail "restore left the broken a.json"
[ "$(cat "$app/b.ini")" = "$(cat "$NH_FLAKE/saved/b.ini")" ] || fail "restore left b.ini missing"

# save refuses an empty JSON file. It once passed (jq prints nothing for it) and was saved as the
# seed.
reset
: >"$app/a.json"
cp "$NH_FLAKE/saved/b.ini" "$app/b.ini"
if rem-sync save; then fail "save accepted an empty a.json"; fi
[ "$(jq -c . "$NH_FLAKE/saved/a.json")" = '{"k":1}' ] ||
  fail "save replaced a.json with an empty file"

# upstream doesn't merge Omarchy's change while the desktop's copy has unsaved changes. It once
# merged it, and the next save overwrote the merge, losing Omarchy's change.
reset
cp "$NH_FLAKE/saved/a.json" "$app/a.json"
printf 'x=1\ny=CHANGED\nz=3\n' >"$app/b.ini"
mkdir -p old new
printf 'x=1\ny=2\nz=3\n' >old/b.ini
printf 'x=1\ny=2\nz=NEW\n' >new/b.ini
if rem-sync upstream "$PWD/old" "$PWD/new"; then fail "upstream merged under unsaved changes"; fi
[ "$(cat "$NH_FLAKE/saved/b.ini")" = "$(cat old/b.ini)" ] || fail "upstream changed the saved b.ini"
