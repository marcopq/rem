# rem-config-restore: put the saved copies of the desktop's files back, dropping unsaved changes.
# Usage: rem-config-restore
# The files are those home/rem-config.nix lists in ~/.config/rem/config-files (see
# rem-config-sync). The saved copy is the user's (user/config/ in their repo), or rem's default
# while there is none. Also fixes a desktop file that is missing or broken. The repo is $NH_FLAKE,
# default ~/nixos-config.
repo="${NH_FLAKE:-$HOME/nixos-config}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
list="$config_home/rem/config-files"
[ $# = 0 ] || { echo "Usage: rem-config-restore" >&2 && exit 2; }
[ -r "$list" ] || { echo "rem-config-restore: $list is missing; run 'rem-switch home'" >&2 && exit 1; }

# The saved copies are normalized (rem-config-sync): JSON with sorted keys, so a desktop file the
# shell rewrote in its own key order is not a change.
normalize() {
  case $1 in
    *.json) jq -S -e 'if type == "object" then . else error("not a JSON object") end' "$1" ;;
    *) cat "$1" ;;
  esac
}

# Writes stdin to $1 through a temporary file in the same folder, so whoever watches $1 (the shell
# reloads shell.json on every write) sees one complete change. Keeps $1's permissions; a new file,
# or one that was a link (into the store, read-only), gets 644.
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
    echo "rem-config-restore: nothing saved for $live" >&2
    status=1 && continue
  fi
  # A missing or broken desktop file always differs.
  if [ -e "$live" ] && current=$(normalize "$live" 2>/dev/null) &&
    [ "$current" = "$(normalize "$saved" 2>/dev/null)" ]; then
    echo "$live: no changes since the last save"
    continue
  fi
  mkdir -p "$(dirname "$live")"
  replace "$live" <"$saved"
  echo "$live: restored from $label"
done <"$list"
exit $status
