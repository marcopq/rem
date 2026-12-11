# rem-config-sync and rem-config-restore with a test repo and a test desktop (its file list, as
# home/rem-config.nix writes it).
set -euo pipefail
unset XDG_CONFIG_HOME
export HOME=$PWD/home NH_FLAKE=$PWD/repo
a=$HOME/.config/app/a.json
b=$HOME/.config/other/b.ini
# Fresh state: a.json saved in the user's repo, b.ini only as rem's default (the user has no copy).
# On the desktop, only a.json's folder exists.
reset() {
  rm -rf "$HOME" "$NH_FLAKE" defaults
  mkdir -p "$HOME/.config/rem" "$NH_FLAKE/user/config/app" defaults "$(dirname "$a")"
  printf '%s\t-\n%s\t%s\n' app/a.json other/b.ini "$PWD/defaults/b.ini" >"$HOME/.config/rem/config-files"
  echo '{"k": 1}' >"$NH_FLAKE/user/config/app/a.json"
  printf 'x=1\ny=2\nz=3\n' >defaults/b.ini
}
fail() { echo "$1" >&2 && exit 1; }
# Runs rem-config-$1: its exit status in $rc, what it printed in $out.
run() {
  rc=0
  out=$(rem-config-"$1" 2>&1) || rc=$?
}
# $1: the exit status expected, $2: text the output must hold, $3: the failure otherwise.
expect() { [ "$rc" = "$1" ] && [[ $out == *"$2"* ]] || fail "$3 (exit $rc): $out"; }

# restore puts the saved copies back when the desktop's file is broken or missing (its folder
# too), the case it is most needed for. It once left both as they were.
reset
echo 'not json' >"$a"
run restore
expect 0 "restored from rem's default" "restore refused the broken or missing files"
[ "$(jq -c . "$a")" = '{"k":1}' ] || fail "restore left the broken a.json"
[ "$(cat "$b")" = "$(cat defaults/b.ini)" ] || fail "restore left b.ini missing"

# sync refuses an empty JSON file. It once passed (jq prints nothing for it) and was saved as the
# seed.
reset
: >"$a"
mkdir -p "$(dirname "$b")"
cp defaults/b.ini "$b"
run sync
expect 1 "$a is not valid" "sync accepted an empty a.json"
[ "$(jq -c . "$NH_FLAKE/user/config/app/a.json")" = '{"k":1}' ] ||
  fail "sync replaced a.json with an empty file"
