# antigravity: Antigravity Desktop (llm-agents' antigravity-hub) inside the agent sandbox. Its data
# goes to ~/.local/share/antigravity-desktop in the sandbox's home: the default, ~/.config, is the
# user's and read-only there. Set by default.nix: $antigravityHub.
# Usage: antigravity [antigravity:// link]
exec "$antigravityHub" --user-data-dir="$HOME/.local/share/antigravity-desktop" "$@"
