# rem-sync: compare, save or restore the desktop's files that rem keeps in the repo.
# Usage: rem-sync [diff|save|restore]
# diff (the default) shows what changed on the desktop since the last save; save copies the
# desktop's files into the repo (commit them when you want); restore puts the saved copies back on
# the desktop, dropping unsaved changes, and runs the file's reload command if it has one. The
# files are listed in ~/.config/rem/sync-files (home/rem-sync.nix). The repo is $NH_FLAKE, default
# ~/nixos-config.
repo="${NH_FLAKE:-$HOME/nixos-config}"
list="${XDG_CONFIG_HOME:-$HOME/.config}/rem/sync-files"
action="${1:-diff}"
case $action in
  diff | save | restore) ;;
  *) echo "Usage: rem-sync [diff|save|restore]" >&2 && exit 2 ;;
esac
[ -r "$list" ] || { echo "rem-sync: $list is missing; run 'nh home switch'" >&2 && exit 1; }

# The saved copies are normalized, so a diff shows only real changes: JSON with sorted keys (the
# shell and Omarchy's commands write the keys in different orders).
normalize() {
  case $1 in
    *.json) jq -S . "$1" ;;
    *) cat "$1" ;;
  esac
}

# Writes stdin to $1 through a temporary file in the same folder, so whoever watches $1 (the shell
# reloads shell.json on every write) sees one complete change. Keeps $1's permissions (the shell
# writes shell.json as 600); a new file gets 644.
replace() {
  local tmp
  tmp=$(mktemp "$(dirname "$1")/.$(basename "$1").XXXXXX")
  if [ -e "$1" ]; then chmod --reference="$1" "$tmp"; else chmod 644 "$tmp"; fi
  cat >"$tmp" && mv -f "$tmp" "$1"
}

status=0
while IFS=$'\t' read -r target saved reload; do
  [ -n "$target" ] || continue
  live="$HOME/$target"
  copy="$repo/$saved"
  if [ ! -e "$live" ]; then
    echo "rem-sync: $live is missing; 'nh home switch' seeds it" >&2 && status=1 && continue
  fi
  if ! current=$(normalize "$live"); then
    echo "rem-sync: $live is not valid; left as is" >&2 && status=1 && continue
  fi
  if [ -e "$copy" ] && [ "$current" = "$(cat "$copy")" ]; then
    echo "$live: no changes since the last save"
    continue
  fi
  case $action in
    diff)
      [ -e "$copy" ] || copy=/dev/null
      # diff exits 1 when the files differ, which is the expected answer here.
      diff -u --label "saved: $saved" --label "desktop: $live" "$copy" - <<<"$current" || [ $? = 1 ]
      ;;
    save)
      mkdir -p "$(dirname "$copy")"
      replace "$copy" <<<"$current"
      echo "$live: saved to $saved"
      ;;
    restore)
      [ -e "$copy" ] || { echo "rem-sync: $saved does not exist; nothing to restore" >&2 && status=1 && continue; }
      replace "$live" <"$copy"
      echo "$live: restored from $saved"
      if [ -n "$reload" ] && ! bash -c "$reload" </dev/null >/dev/null; then
        echo "rem-sync: '$reload' failed; the change applies on the next login" >&2 && status=1
      fi
      ;;
  esac
done <"$list"
exit $status
