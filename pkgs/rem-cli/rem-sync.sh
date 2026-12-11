# rem-sync-diff, rem-sync-save, rem-sync-restore: the desktop's files the user keeps in their repo.
# Usage: rem-sync-diff | rem-sync-save | rem-sync-restore
# The files are those under ~/.config that rem ships a default for (rem's home/config/) or the
# user keeps a copy of (their repo's user/config/, same paths); home/rem-sync.nix lists them in
# ~/.config/rem/sync-files. The saved copy is the user's, or rem's default while there is none.
# diff shows what changed on the desktop since the last save; save copies the desktop's changed
# files into user/config/ (commit them when you want); restore puts the saved copies back on the
# desktop, dropping unsaved changes (also when the desktop's file is missing or broken).
# Set by default.nix: $action (diff, save or restore). The repo is $NH_FLAKE, default
# ~/nixos-config.
repo="${NH_FLAKE:-$HOME/nixos-config}"
config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
list="$config_home/rem/sync-files"
[ $# = 0 ] || { echo "Usage: rem-sync-$action" >&2 && exit 2; }
[ -r "$list" ] || { echo "rem-sync-$action: $list is missing; run 'rem-switch home'" >&2 && exit 1; }

# The saved copies are normalized, so a diff shows only real changes: JSON with sorted keys (the
# shell and Omarchy's commands write the keys in different orders). A JSON file must hold an
# object: an empty one would otherwise pass (jq prints nothing) and be saved as a seed.
normalize() {
  case $1 in
    *.json) jq -S -e 'if type == "object" then . else error("not a JSON object") end' "$1" ;;
    *) cat "$1" ;;
  esac
}

# Writes stdin to $1 through a temporary file in the same folder, so whoever watches $1 (the shell
# reloads shell.json on every write) sees one complete change. Keeps $1's permissions; a new file
# gets 644.
replace() {
  local tmp
  tmp=$(mktemp "$(dirname "$1")/.$(basename "$1").XXXXXX")
  if [ -e "$1" ]; then chmod --reference="$1" "$tmp"; else chmod 644 "$tmp"; fi
  cat >"$tmp" && mv -f "$tmp" "$1"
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
  # What is wrong with the desktop's file, if anything; restore fixes both.
  problem=""
  if [ ! -e "$live" ]; then
    problem="is missing"
  elif ! current=$(normalize "$live" 2>/dev/null); then
    problem="is not valid"
  elif [ "$current" = "$(normalize "$saved" 2>/dev/null)" ]; then
    echo "$live: no changes since the last save"
    continue
  fi
  if [ -n "$problem" ] && [ "$action" != restore ]; then
    echo "rem-sync-$action: $live $problem; 'rem-sync-restore' puts the saved copy back" >&2
    status=1 && continue
  fi
  case $action in
    diff)
      # diff exits 1 when the files differ, which is the expected answer here.
      diff -u --label "saved: $label" --label "desktop: $live" \
        <(normalize "$saved" 2>/dev/null) - <<<"$current" || [ $? = 1 ]
      ;;
    save)
      mkdir -p "$(dirname "$copy")"
      replace "$copy" <<<"$current"
      echo "$live: saved to user/config/$rel"
      ;;
    restore)
      [ "$saved" != /dev/null ] || { echo "rem-sync-restore: nothing saved for $live" >&2 && status=1 && continue; }
      mkdir -p "$(dirname "$live")"
      replace "$live" <"$saved"
      echo "$live: restored from $label"
      ;;
  esac
done <"$list"
exit $status
