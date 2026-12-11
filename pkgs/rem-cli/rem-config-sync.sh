# rem-config-sync: save the desktop's changed files into the user's repo (user/config/).
# Usage: rem-config-sync
# The files are those under ~/.config that rem ships a default for (rem's home/config/) or the
# user keeps a copy of (their repo's user/config/, same paths); home/rem-config.nix lists them in
# ~/.config/rem/config-files. The saved copy is the user's, or rem's default while there is none.
# Shows what changed in each file since the last save and copies it into user/config/. Until you
# commit, `git diff` there shows it again and `git restore` drops it; a file saved for the first
# time is new to git: `git add` it to keep it (a flake only sees tracked files), delete it to drop
# it. rem-config-restore puts the saved copies back on the desktop. The repo is $NH_FLAKE, default
# ~/nixos-config.
repo="${NH_FLAKE:-$HOME/nixos-config}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
list="$config_home/rem/config-files"
[ $# = 0 ] || { echo "Usage: rem-config-sync" >&2 && exit 2; }
[ -r "$list" ] || { echo "rem-config-sync: $list is missing; run 'rem-switch-home'" >&2 && exit 1; }

# The saved copies are normalized, so a diff shows only real changes: JSON with sorted keys (the
# shell and Omarchy's commands write the keys in different orders). A JSON file must hold an
# object: an empty one would otherwise pass (jq prints nothing) and be saved as a seed.
normalize() {
  case $1 in
    *.json) jq -S -e 'if type == "object" then . else error("not a JSON object") end' "$1" ;;
    *) cat "$1" ;;
  esac
}

# Writes stdin to $1 through a temporary file in the same folder, so whoever watches $1 sees one
# complete change. Keeps $1's permissions; a new file, or one that was a link (into the store,
# read-only), gets 644.
replace() {
  local tmp
  tmp=$(mktemp "$(dirname "$1")/.$(basename "$1").XXXXXX")
  cat >"$tmp" || { rm -f "$tmp" && return 1; }
  if [ -e "$1" ] && [ ! -L "$1" ]; then chmod --reference="$1" "$tmp"; else chmod 644 "$tmp"; fi
  mv -f "$tmp" "$1"
}

status=0
while IFS=$'\t' read -r rel default; do
  [ -n "$rel" ] || continue
  live="$config_home/$rel"
  copy="$repo/user/config/$rel"
  # The saved copy: the user's, else rem's default.
  if [ -e "$copy" ]; then
    saved=$copy
    label="user/config/$rel"
  elif [ "$default" != - ]; then
    saved=$default
    label="rem's default"
  else
    saved=/dev/null
    label="(nothing saved)"
  fi
  if [ ! -e "$live" ]; then
    echo "rem-config-sync: $live is missing; 'rem-config-restore' puts the saved copy back" >&2
    status=1 && continue
  elif ! current=$(normalize "$live" 2>/dev/null); then
    echo "rem-config-sync: $live is not valid; 'rem-config-restore' puts the saved copy back" >&2
    status=1 && continue
  elif [ "$current" = "$(normalize "$saved" 2>/dev/null)" ]; then
    echo "$live: no changes since the last save"
    continue
  fi
  # diff exits 1 when the files differ, which is the expected answer here.
  diff -u --label "saved: $label" --label "desktop: $live" \
    <(normalize "$saved" 2>/dev/null) - <<<"$current" || [ $? = 1 ]
  mkdir -p "$(dirname "$copy")"
  replace "$copy" <<<"$current"
  echo "$live: saved to user/config/$rel"
done <"$list"
exit $status
