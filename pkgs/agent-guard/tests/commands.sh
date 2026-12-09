# Runs every case in ./commands through agent-guard, as Claude Code sends a Bash command, and fails
# on any decision that differs. A block must come from the named rule: agent-guard also blocks on
# its own errors, which must not pass for a rule.
# Usage: commands.sh <commands file>
# shellcheck disable=SC2329 # allow and block are called by the commands file
set -euo pipefail
export XDG_STATE_HOME=$PWD/state # agent-guard's log of blocked commands
failed=0
# $1: the rule that must block, or empty to allow; $2: the command.
check() {
  local rc=0 err
  err=$(jq -n --arg c "$2" '{tool_input: {command: $c}}' | agent-guard 2>&1 >/dev/null) || rc=$?
  if [ -z "$1" ]; then
    [ "$rc" = 0 ] && return
    echo "expected allow, got exit $rc: $2" >&2
  else
    [ "$rc" = 2 ] && [[ $err == *": blocked ($1)."* ]] && return
    echo "expected block ($1), got exit $rc: $2" >&2
  fi
  [ -z "$err" ] || echo "  agent-guard said: $err" >&2
  failed=1
}
allow() { check "" "$1"; }
block() { check "$1" "$2"; }
# shellcheck source=/dev/null
source "$1"
exit "$failed"
