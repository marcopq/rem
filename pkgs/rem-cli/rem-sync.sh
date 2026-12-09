# rem-sync: compare, save or restore the desktop's files that rem keeps in the repo.
# Usage: rem-sync [diff|save|restore] | rem-sync upstream <old Omarchy source> <new Omarchy source>
# diff (the default) shows what changed on the desktop since the last save; save copies the
# desktop's files into the repo (commit them when you want); restore puts the saved copies back on
# the desktop, dropping unsaved changes (also when the desktop's file is missing or broken), and
# runs the file's reload command if it has one.
# upstream (run by rem-update) takes Omarchy's changes between two releases into the saved copies
# of the files that started as Omarchy's: merged with git merge-file (skipped while the desktop's
# file has unsaved changes), or for JSON only shown; it never touches the desktop.
# The files are listed in ~/.config/rem/sync-files (home/rem-sync.nix). The repo is $NH_FLAKE,
# default ~/nixos-config.
repo="${NH_FLAKE:-$HOME/nixos-config}"
list="${XDG_CONFIG_HOME:-$HOME/.config}/rem/sync-files"
usage="Usage: rem-sync [diff|save|restore] | rem-sync upstream <old Omarchy> <new Omarchy>"
action="${1:-diff}"
case $action in
  diff | save | restore) [ $# -le 1 ] || { echo "$usage" >&2 && exit 2; } ;;
  upstream) [ $# = 3 ] || { echo "$usage" >&2 && exit 2; } ;;
  *) echo "$usage" >&2 && exit 2 ;;
esac
[ -r "$list" ] || { echo "rem-sync: $list is missing; run 'nh home switch'" >&2 && exit 1; }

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

if [ "$action" = upstream ]; then
  old="$2"
  new="$3"
  merged=0
  while IFS=$'\t' read -r target saved _ upstream; do
    [ -n "$saved" ] && [ "$upstream" != - ] || continue
    live="$HOME/$target"
    copy="$repo/$saved"
    if [ ! -e "$new/$upstream" ]; then
      echo ">>> Omarchy no longer has $upstream; $saved stays as it is" && continue
    fi
    if [ ! -e "$old/$upstream" ]; then
      echo ">>> $upstream is new in this Omarchy release; compare it with $saved by hand" && continue
    fi
    cmp -s "$old/$upstream" "$new/$upstream" && continue
    echo ">>> Omarchy changed $upstream, the original of $saved:"
    case $saved in
      *.json)
        diff -u --label "old $upstream" --label "new $upstream" \
          <(jq -S . "$old/$upstream") <(jq -S . "$new/$upstream") || [ $? = 1 ]
        echo ">>> Not merged (JSON): make the changes you want on the desktop, then 'rem-sync save'."
        ;;
      *)
        diff -u --label "old $upstream" --label "new $upstream" "$old/$upstream" "$new/$upstream" || [ $? = 1 ]
        # Merging under unsaved desktop changes would lose one side: saving them would overwrite
        # the merge, restoring the merge would drop them.
        if [ -e "$live" ] && [ "$(normalize "$live" 2>/dev/null || true)" != "$(cat "$copy")" ]; then
          echo ">>> Not merged: $live has changes not saved yet. Run 'rem-sync save' (or 'rem-sync"
          echo ">>> restore' to drop them), then: rem-sync upstream $old $new"
          status=1 && continue
        fi
        # Exit status: 0 merged, 1-127 the number of conflicts (marked in the file), more an error.
        rc=0
        git merge-file -L "$saved" -L "Omarchy, old" -L "Omarchy, new" \
          "$copy" "$old/$upstream" "$new/$upstream" || rc=$?
        if [ "$rc" = 0 ]; then
          echo ">>> Merged into $saved." && merged=1
        elif [ "$rc" -le 127 ]; then
          echo ">>> Merged into $saved with $rc conflict(s): resolve the <<<<<<< marks there." && merged=1
          status=1
        else
          echo "rem-sync: could not merge into $saved" >&2 && status=1
        fi
        ;;
    esac
  done <"$list"
  if [ "$merged" = 1 ]; then
    echo ">>> Review the merged copies with 'git diff' (commit them with flake.lock), then put them"
    echo ">>> on the desktop with 'rem-sync restore'."
  fi
  exit $status
fi

while IFS=$'\t' read -r target saved reload _; do
  [ -n "$target" ] || continue
  live="$HOME/$target"
  copy="$repo/$saved"
  # What is wrong with the desktop's file, if anything; restore fixes both.
  problem=""
  if [ ! -e "$live" ]; then
    problem="is missing"
  elif ! current=$(normalize "$live" 2>/dev/null); then
    problem="is not valid"
  elif [ -e "$copy" ] && [ "$current" = "$(cat "$copy")" ]; then
    echo "$live: no changes since the last save"
    continue
  fi
  if [ -n "$problem" ] && [ "$action" != restore ]; then
    echo "rem-sync: $live $problem; 'rem-sync restore' puts the saved copy back" >&2
    status=1 && continue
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
      mkdir -p "$(dirname "$live")"
      replace "$live" <"$copy"
      echo "$live: restored from $saved"
      if [ "$reload" != - ] && ! bash -c "$reload" </dev/null >/dev/null; then
        echo "rem-sync: '$reload' failed; the change applies on the next login" >&2 && status=1
      fi
      ;;
  esac
done <"$list"
exit $status
