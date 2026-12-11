# rem-pkg-drop: remove packages installed with rem-pkg-add, without a password.
# Usage: rem-pkg-drop <packages...>
# Removes the names from the user's lists in their repo, user/packages.json (every machine) and
# hosts/<this host>/packages.json, and applies the home config (rem-switch home). A name in neither
# list is reported (rem or the user's home.nix may install it); if none was there, it fails. If the
# switch fails or is interrupted, the lists are put back as they were. Nothing is committed. The
# repo is $NH_FLAKE, default ~/nixos-config. Set by default.nix: $hostName.
repo="${NH_FLAKE:-$HOME/nixos-config}"
export NH_FLAKE="$repo"

[ $# -gt 0 ] || { echo "Usage: rem-pkg-drop <packages...>" >&2 && exit 2; }

# The lists that exist, each checked as rem-pkg-add does.
rels=()
for rel in user/packages.json "hosts/$hostName/packages.json"; do
  list="$repo/$rel"
  [ -f "$list" ] || continue
  if [ -e "$repo/.git" ] && ! git -C "$repo" ls-files --error-unmatch "$rel" >/dev/null 2>&1; then
    echo "rem-pkg-drop: git does not track $list: 'git add' it" >&2 && exit 1
  fi
  jq -e 'type == "array" and all(type == "string")' "$list" >/dev/null 2>&1 ||
    { echo "rem-pkg-drop: $list must be a JSON list of package names" >&2 && exit 1; }
  rels+=("$rel")
done

found=()
missing=()
for name in "$@"; do
  hit=0
  for rel in "${rels[@]}"; do
    if jq -e --arg n "$name" 'index($n) != null' <"$repo/$rel" >/dev/null; then hit=1; fi
  done
  if [ "$hit" = 1 ]; then found+=("$name"); else missing+=("$name"); fi
done
if [ ${#missing[@]} != 0 ]; then
  echo "Not in your lists (rem or your home.nix may install them): ${missing[*]}" >&2
fi
[ ${#found[@]} != 0 ] || exit 1

# From here on, any failure or interruption (Ctrl-C, the window closed) puts the lists back.
saved=$(mktemp -d)
for rel in "${rels[@]}"; do
  mkdir -p "$saved/$(dirname "$rel")" && cp "$repo/$rel" "$saved/$rel"
done
applied=0
restore() {
  for rel in "${rels[@]}"; do cp "$saved/$rel" "$repo/$rel"; done
  echo "rem-pkg-drop: the lists were put back as they were" >&2
}
trap 'if [ "$applied" = 0 ]; then restore; fi; rm -rf "$saved"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Each list written in one go (a temporary file in the same folder, then mv).
for rel in "${rels[@]}"; do
  list="$repo/$rel"
  tmp=$(mktemp "$list.XXXXXX")
  jq --args '. - $ARGS.positional' "${found[@]}" <"$list" >"$tmp"
  chmod --reference="$list" "$tmp"
  mv -f "$tmp" "$list"
done
echo ">>> Removed from your lists: ${found[*]}"

rem-switch home
applied=1
echo ">>> Uninstalled: ${found[*]} (commit the lists when you want)"
