# rem-sync with a test repo and a test desktop (its file list, as home/rem-sync.nix writes it).
set -euo pipefail
unset XDG_CONFIG_HOME
export HOME=$PWD/home NH_FLAKE=$PWD/repo
a=$HOME/.config/app/a.json
b=$HOME/.config/other/b.ini
# Fresh state: a JSON file and a text file whose original is Omarchy's b.ini, both saved. On the
# desktop, only a.json's folder exists.
reset() {
  rm -rf "$HOME" "$NH_FLAKE"
  mkdir -p "$HOME/.config/rem" "$NH_FLAKE/saved" "$(dirname "$a")"
  printf '%s\t%s\t-\t-\n%s\t%s\t-\t%s\n' .config/app/a.json saved/a.json \
    .config/other/b.ini saved/b.ini b.ini >"$HOME/.config/rem/sync-files"
  echo '{"k": 1}' >"$NH_FLAKE/saved/a.json"
  printf 'x=1\ny=2\nz=3\n' >"$NH_FLAKE/saved/b.ini"
}
fail() { echo "$1" >&2 && exit 1; }
# Runs rem-sync: its exit status in $rc, what it printed in $out.
run() {
  rc=0
  out=$(rem-sync "$@" 2>&1) || rc=$?
}
# $1: the exit status expected, $2: text the output must hold, $3: the failure otherwise.
expect() { [ "$rc" = "$1" ] && [[ $out == *"$2"* ]] || fail "$3 (exit $rc): $out"; }

# restore puts the saved copies back when the desktop's file is broken or missing (its folder
# too), the case it is most needed for. It once left both as they were.
reset
echo 'not json' >"$a"
run restore
expect 0 "restored from saved/b.ini" "restore refused the broken or missing files"
[ "$(jq -c . "$a")" = '{"k":1}' ] || fail "restore left the broken a.json"
[ "$(cat "$b")" = "$(cat "$NH_FLAKE/saved/b.ini")" ] || fail "restore left b.ini missing"

# save refuses an empty JSON file. It once passed (jq prints nothing for it) and was saved as the
# seed.
reset
: >"$a"
mkdir -p "$(dirname "$b")"
cp "$NH_FLAKE/saved/b.ini" "$b"
run save
expect 1 "$a is not valid" "save accepted an empty a.json"
[ "$(jq -c . "$NH_FLAKE/saved/a.json")" = '{"k":1}' ] ||
  fail "save replaced a.json with an empty file"

# upstream doesn't merge Omarchy's change while the desktop's copy has unsaved changes. It once
# merged it, and the next save overwrote the merge, losing Omarchy's change.
reset
cp "$NH_FLAKE/saved/a.json" "$a"
mkdir -p "$(dirname "$b")"
printf 'x=1\ny=CHANGED\nz=3\n' >"$b"
mkdir -p old new
printf 'x=1\ny=2\nz=3\n' >old/b.ini
printf 'x=1\ny=2\nz=NEW\n' >new/b.ini
run upstream "$PWD/old" "$PWD/new"
expect 1 "$b has changes not saved yet" "upstream merged under unsaved changes"
[ "$(cat "$NH_FLAKE/saved/b.ini")" = "$(cat old/b.ini)" ] || fail "upstream changed the saved b.ini"
