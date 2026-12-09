# agent-sandbox --build, the sandbox rem-apply builds the agent's commits in.
# Set by ./default.nix: $agentRepoInBuild (where rem-apply reads the agent's clone).
set -euo pipefail
: "${agentRepoInBuild:?}"
export HOME=$PWD/home XDG_RUNTIME_DIR=$PWD/run USER=test
agent_home=$HOME/.local/share/agent-sandbox/home
mkdir -p "$HOME/nixos-config" "$HOME/other-repo" "$XDG_RUNTIME_DIR" "$agent_home/nixos-config"
echo private >"$HOME/other-repo/file"
echo agent >"$agent_home/nixos-config/file"
cat=$(type -P cat)

# It starts: a stray `{wl_keep}>&-` on its exec line once made every rem-apply fail with
# "wl_keep: ambiguous redirect".
agent-sandbox --build "$(type -P true)"

if [ "$(agent-sandbox --build "$cat" "$agentRepoInBuild/file")" != agent ]; then
  echo "the agent's clone is not at $agentRepoInBuild" >&2
  exit 1
fi

# A symlink the agent leaves in its home resolves inside the sandbox, where the user's home is
# empty but for their repo. Mounting ~/nixos-config by itself once followed it on the host, so
# rem-apply read whichever of the user's folders the agent pointed it to.
mv "$agent_home/nixos-config" "$agent_home/clone"
ln -s "$HOME/other-repo" "$agent_home/nixos-config"
if agent-sandbox --build "$cat" "$agentRepoInBuild/file" 2>/dev/null; then
  echo "the agent's symlink reached the user's other-repo" >&2
  exit 1
fi
