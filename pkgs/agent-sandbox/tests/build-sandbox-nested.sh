# agent-sandbox --build with a nested hostRepo (repos/nixos-config, rem.paths.userConfig).
# Verifies nested bind-mounts inside --tmpfs "$HOME" and that sibling folders under ~/repos/ stay
# hidden from the build sandbox and from agent symlinks.
set -euo pipefail
: "${agentSandboxNested:?}"
: "${agentRepoInBuild:?}"

export HOME=$PWD/home XDG_RUNTIME_DIR=$PWD/run USER=test
agent_home=$HOME/.local/share/agent-sandbox/home
mkdir -p "$HOME/repos/nixos-config" "$HOME/repos/secret" "$XDG_RUNTIME_DIR" "$agent_home/nixos-config"
echo user-repo >"$HOME/repos/nixos-config/file"
echo top-secret >"$HOME/repos/secret/file"
echo agent >"$agent_home/nixos-config/file"
cat=$(type -P cat)

if [ "$("$agentSandboxNested" --build "$cat" "$HOME/repos/nixos-config/file")" != user-repo ]; then
  echo "nested hostRepo is not mounted at $HOME/repos/nixos-config" >&2
  exit 1
fi

if "$agentSandboxNested" --build "$cat" "$HOME/repos/secret/file" 2>/dev/null; then
  echo "sibling folder under ~/repos/ leaked into build sandbox" >&2
  exit 1
fi

if [ "$("$agentSandboxNested" --build "$cat" "$agentRepoInBuild/file")" != agent ]; then
  echo "the agent's clone is not at $agentRepoInBuild" >&2
  exit 1
fi

mv "$agent_home/nixos-config" "$agent_home/clone"
ln -s "$HOME/repos/secret" "$agent_home/nixos-config"
if "$agentSandboxNested" --build "$cat" "$agentRepoInBuild/file" 2>/dev/null; then
  echo "the agent's symlink reached ~/repos/secret" >&2
  exit 1
fi

# Runtime guard rejects a hostRepo symlink pointing into the sandbox home.
rm -rf "$HOME/repos/nixos-config"
ln -s "$agent_home" "$HOME/repos/nixos-config"
if "$agentSandboxNested" --build "$(type -P true)" 2>/dev/null; then
  echo "runtime guard accepted hostRepo symlink pointing into sandbox home" >&2
  exit 1
fi
