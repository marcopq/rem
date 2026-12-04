#!/usr/bin/env bash
# Syncs this repo to the NixOS test VM, runs `nixos-rebuild switch` and `nh home switch`, and
# reloads live Plasma daemons that cache ~/.config/*rc in memory (PowerDevil, ScreenSaver, KWin).
#   scripts/vm/deploy.sh              (defaults to host nixos-vm, flake target nixos-vm)
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SSH_HOST="${SSH_HOST:-nixos-vm}"
FLAKE_HOST="${FLAKE_HOST:-nixos-vm}"

echo "==> Syncing repo to $SSH_HOST:~/nixos-config"
tar czf - --exclude=.git --exclude=result --exclude="result-*" -C "$REPO_DIR" . \
    | ssh "$SSH_HOST" 'rm -rf ~/nixos-config && mkdir -p ~/nixos-config && tar xzf - -C ~/nixos-config'

echo "==> Running nixos-rebuild switch (#$FLAKE_HOST)"
ssh "$SSH_HOST" "sudo nixos-rebuild switch --flake path:/home/marco/nixos-config#$FLAKE_HOST"

echo "==> Running nh home switch (#marco@$FLAKE_HOST)"
ssh "$SSH_HOST" "bash -c 'nh home switch path:/home/marco/nixos-config -c marco@$FLAKE_HOST'"

if ssh "$SSH_HOST" 'pgrep -u "$USER" -f "/bin/plasmashell([[:space:]]|\$)" >/dev/null'; then
    echo "==> Reloading Plasma session daemons"
    "$REPO_DIR/scripts/vm/run-in-session.sh" '
        systemctl --user restart plasma-powerdevil.service 2>/dev/null || true
        busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.kde.screensaver configure 2>/dev/null || true
        busctl --user call org.kde.KWin /KWin org.kde.KWin reconfigure 2>/dev/null || true
    '
fi

echo "==> Done"
