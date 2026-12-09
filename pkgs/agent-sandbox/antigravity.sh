# antigravity: Antigravity Desktop (llm-agents' antigravity-hub) inside the agent sandbox. Its data
# goes to ~/.local/share/antigravity-desktop in the sandbox's home: the default, ~/.config, is the
# user's and read-only there. Set by default.nix: $antigravityHub.
# Usage: antigravity [antigravity:// link]

# /tmp is private to each copy of the sandbox. Electron's single-instance socket goes to $TMPDIR:
# a directory in the sandbox's home lets a second copy (e.g. one opening an antigravity:// login
# link) hand over to the running one.
export TMPDIR=$HOME/.cache/antigravity-tmp
mkdir -p "$TMPDIR"
# --password-store=basic: no keyring; the sandbox never gets org.freedesktop.secrets.
exec "$antigravityHub" --user-data-dir="$HOME/.local/share/antigravity-desktop" \
  --password-store=basic "$@"
