# Runs every case in ./commands through agent-guard, as Claude Code sends a Bash command, and fails
# on any decision that differs.
# Usage: commands.sh <commands file>
# shellcheck disable=SC2329 # allow and block are called by the commands file
set -euo pipefail
export XDG_STATE_HOME=$PWD/state # agent-guard's log of blocked commands
failed=0
check() { # $1 allow|block, $2 the command
  local rc=0
  jq -n --arg c "$2" '{tool_input: {command: $c}}' | agent-guard 2>/dev/null || rc=$?
  case "$1:$rc" in
    allow:0 | block:2) ;;
    *)
      echo "expected $1, got exit $rc: $2" >&2
      failed=1
      ;;
  esac
}
allow() { check allow "$1"; }
block() { check block "$1"; }
# shellcheck source=/dev/null
source "$1"
exit "$failed"
