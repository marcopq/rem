# rem-pkg-add: install packages from nixpkgs for this user, without a password.
# Usage: rem-pkg-add <packages...>
# The names are nixpkgs attribute names (`hello`, `kdePackages.kate`). Adds them to
# user/packages.json in the user's repo (every machine; home/packages.nix installs it) and applies
# the home config (rem-switch-home: no password, unless the system must be applied first). If that
# fails or is interrupted, the list is put back as it was. Nothing is committed: commit the list
# when you want. The repo is $NH_FLAKE, default ~/nixos-config.
repo="${NH_FLAKE:-$HOME/nixos-config}"
export NH_FLAKE="$repo"
rel=user/packages.json
list="$repo/$rel"

[ $# -gt 0 ] || { echo "Usage: rem-pkg-add <packages...>" >&2 && exit 2; }
for name in "$@"; do
  [[ $name =~ ^[A-Za-z0-9_][A-Za-z0-9_+-]*(\.[A-Za-z0-9_][A-Za-z0-9_+-]*)*$ ]] ||
    { echo "rem-pkg-add: '$name' is not a nixpkgs attribute name" >&2 && exit 2; }
done

# The list ships with the user's repo (rem's template). A flake sees only the files git tracks, so
# an untracked list would be skipped without a word.
[ -f "$list" ] || { echo "rem-pkg-add: $list is missing: create it with [] and 'git add' it" >&2 && exit 1; }
if [ -e "$repo/.git" ] && ! git -C "$repo" ls-files --error-unmatch "$rel" >/dev/null 2>&1; then
  echo "rem-pkg-add: git does not track $list: 'git add' it" >&2 && exit 1
fi
jq -e 'type == "array" and all(type == "string")' "$list" >/dev/null 2>&1 ||
  { echo "rem-pkg-add: $list must be a JSON list of package names" >&2 && exit 1; }

if jq -e --args '($ARGS.positional - .) | length == 0' -- "$@" <"$list" >/dev/null; then
  echo "Already in $rel: $*"
  exit 0
fi

# From here on, any failure or interruption (Ctrl-C, the window closed) puts the list back.
saved=$(mktemp)
cp "$list" "$saved"
applied=0
tmp=""
restore() {
  rm -f "$tmp"
  if [ "$applied" = 0 ]; then
    # --remove-destination: also when the list is read-only.
    cp --remove-destination "$saved" "$list" && echo "rem-pkg-add: $rel put back as it was" >&2
  fi
  rm -f "$saved"
}
trap restore EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Written in one go (a temporary file in the same folder, then mv).
tmp=$(mktemp "$list.XXXXXX")
jq --args '. + $ARGS.positional | unique' -- "$@" <"$list" >"$tmp"
chmod --reference="$list" "$tmp"
mv -f "$tmp" "$list"
tmp=""
echo ">>> Added to $rel: $*"

rem-switch-home
applied=1
echo ">>> Installed: $* (commit $rel when you want)"
