#!/usr/bin/env bash
# Copies the user's repo and this rem checkout to the NixOS test VM (~/nixos-config and ~/rem,
# working trees as they are) and applies the VM's host with that rem: `nixos-rebuild switch` and
# `nh home switch`.
#   scripts/vm/deploy.sh              (defaults to host nixos-vm, flake target nixos-vm)
# The user's repo is $NH_FLAKE, default ~/nixos-config; the VM's user is the one running this.
set -euo pipefail

REM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
USER_REPO="${NH_FLAKE:-$HOME/nixos-config}"
SSH_HOST="${SSH_HOST:-nixos-vm}"
FLAKE_HOST="${FLAKE_HOST:-nixos-vm}"

# $1: the local folder, $2: its folder in the VM's home.
sync() {
  echo "==> Syncing $1 to $SSH_HOST:~/$2"
  tar czf - --exclude=.git --exclude=result --exclude="result-*" -C "$1" . |
    ssh "$SSH_HOST" "bash -c 'rm -rf ~/$2 && mkdir -p ~/$2 && tar xzf - -C ~/$2'"
}
sync "$USER_REPO" nixos-config
sync "$REM_DIR" rem

echo "==> Running nixos-rebuild switch (#$FLAKE_HOST)"
ssh "$SSH_HOST" "bash -c 'sudo nixos-rebuild switch --flake path:\$HOME/nixos-config#$FLAKE_HOST --override-input rem path:\$HOME/rem'"

echo "==> Running nh home switch (#$USER@$FLAKE_HOST)"
ssh "$SSH_HOST" "bash -c 'nh home switch path:\$HOME/nixos-config -c $USER@$FLAKE_HOST --override-input rem path:\$HOME/rem'"

echo "==> Done"
