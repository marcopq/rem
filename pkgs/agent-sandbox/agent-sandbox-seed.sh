# agent-sandbox-seed: inside the sandbox, before the agents start: apply the host's Claude and
# Antigravity preferences (keeping keys changed inside), install the sandbox instructions for
# Claude and Gemini, and clone the user's repos the first time (their config and, if they have
# one, the rem checkout). Then run the command.
# Usage: agent-sandbox-seed <command> [args...]
# The files come from the sandbox's config ($AGENT_SANDBOX_CONFIG, .seed); set by default.nix:
# $hostRepoInside, $hostRemInside.

config=${AGENT_SANDBOX_CONFIG:?agent-sandbox-seed: run it inside agent-sandbox}
seed() { jq -r ".seed.$1" "$config"; }

# One seed at a time: two copies of the sandbox may start together (T3's server, Antigravity).
# The lock is released before the command runs.
exec {lock}>"$HOME/.agent-sandbox-seed.lock"
flock "$lock"

# Merges the JSON file $2 into the settings file $1, creating it if missing.
merge() {
  local target=$1 source=$2 tmp
  mkdir -p "$(dirname "$target")"
  [ -s "$target" ] || echo '{}' >"$target"
  tmp=$(mktemp "$target.XXXXXX")
  if jq -s '.[0] * .[1]' "$target" "$source" >"$tmp" &&
    chmod --reference="$target" "$tmp" && mv -f "$tmp" "$target"; then
    :
  else
    rm -f "$tmp"
    echo "agent-sandbox-seed: invalid $target, left as is" >&2
  fi
}

merge "$HOME/.claude/settings.json" "$(seed claudeSettings)"
install -m 644 "$(seed instructions)" "$HOME/.claude/CLAUDE.md"
install -D -m 644 "$(seed instructions)" "$HOME/.gemini/AGENTS.md"

agy=$HOME/.gemini/antigravity-cli/settings.json
merge "$agy" "$(seed antigravitySettings)"
chmod 600 "$agy"

# --no-hardlinks: hard-linked objects would let the clone write into the user's repo.
if [ ! -e "$HOME/nixos-config/.git" ]; then
  git clone --quiet --no-hardlinks "$hostRepoInside" "$HOME/nixos-config"
fi
if [ -d "$hostRemInside" ] && [ ! -e "$HOME/rem/.git" ]; then
  git clone --quiet --no-hardlinks "$hostRemInside" "$HOME/rem"
fi
# rem-build builds with the agent's rem clone, published or not (rem-cli's lib/repos.sh), as
# rem-apply applies it: only when the user has a rem checkout.
if [ -d "$hostRemInside" ] && [ -e "$HOME/rem/.git" ]; then
  export REM_REPO=$HOME/rem
fi
exec {lock}>&-
exec "$@"
