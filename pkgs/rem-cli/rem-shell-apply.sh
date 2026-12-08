# rem-shell-apply: apply rem's shell settings through Omarchy's own commands, each one only once.
# Usage: rem-shell-apply [--wait] <enable:<id> | disable:<id> | dock-visibility:<value>>...
# A marker in ~/.local/state/rem/applied/<action> records each success; delete it to apply again.
# enable/disable go through the running shell: without --wait, nothing runs if it is not up.
export PATH="$PATH:/run/current-system/sw/bin" # Omarchy's commands, also from activation
state="${XDG_STATE_HOME:-$HOME/.local/state}/rem/applied"
wait=0
if [ "${1:-}" = --wait ]; then wait=1 && shift; fi

# Nothing to do when every action has its marker: do not wait for the shell.
pending=0
for action in "$@"; do [ -e "$state/$action" ] || pending=1; done
[ "$pending" = 1 ] || exit 0

up() { omarchy-shell shell ping >/dev/null 2>&1; }
for _ in $(seq $((wait * 60))); do
  if up; then break; fi
  sleep 1
done
up || { echo "rem-shell-apply: Omarchy's shell is not running; nothing applied" >&2 && exit $wait; }

mkdir -p "$state"
exec 3>/dev/null
status=0
for action in "$@"; do
  [ -e "$state/$action" ] && continue
  arg=${action#*:}
  case $action in
    enable:*) cmd=(omarchy-plugin-enable "$arg") ;;
    disable:*) cmd=(omarchy-plugin-disable "$arg") ;;
    dock-visibility:*) cmd=(omarchy-dock visibility "$arg") ;;
    *) echo "rem-shell-apply: unknown action $action" >&2 && status=1 && continue ;;
  esac
  # A plugin linked a moment ago may not be discovered yet: rescan and try again. Only the last
  # try's errors are shown.
  for try in 1 2 3 4 5; do
    err=3
    [ "$try" = 5 ] && err=2
    if "${cmd[@]}" >/dev/null 2>&"$err"; then touch "$state/$action" && break; fi
    [ "$try" = 5 ] && echo "rem-shell-apply: '${cmd[*]}' failed" >&2 && status=1 && break
    omarchy-shell -q shell rescanPlugins && sleep 1
  done
done
exit $status
