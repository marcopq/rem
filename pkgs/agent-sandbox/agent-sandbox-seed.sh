# agent-sandbox-seed: inside the sandbox, before the agents start: apply the host's Claude and
# Antigravity preferences (keeping keys changed inside), install the sandbox instructions for
# Claude and Gemini, and clone the user's repo the first time. Then run the command.
# Usage: agent-sandbox-seed <command> [args...]
# The files come from the sandbox's config ($AGENT_SANDBOX_CONFIG, .seed); set by default.nix:
# $hostRepoInside.

config=${AGENT_SANDBOX_CONFIG:?agent-sandbox-seed: run it inside agent-sandbox}
seed() { jq -r ".seed.$1" "$config"; }

# Merges the JSON file $2 into the settings file $1, creating it if missing.
merge() {
  local target=$1 source=$2
  mkdir -p "$(dirname "$target")"
  [ -s "$target" ] || echo '{}' >"$target"
  if jq -s '.[0] * .[1]' "$target" "$source" >"$target.new"; then
    chmod --reference="$target" "$target.new"
    mv -f "$target.new" "$target"
  else
    rm -f "$target.new"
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
exec "$@"
