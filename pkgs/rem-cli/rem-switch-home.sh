# rem-switch-home: apply the user's home config (Home Manager, no password); when the running
# system is older than the one the repo builds, apply the system first (rem-switch).
# Usage: rem-switch-home
# Home Manager and the system are built from one nixpkgs, so the home config must not run ahead of
# the system (after a `git pull` that brought a newer flake.lock, say). It never lowers the
# system: when the running one is newer, or their order is unknown, it stops. Builds the rem the
# user's flake.lock pins, or $REM_REPO's checkout (lib/repos.sh). Set by default.nix: $hostName,
# $user.
if [ $# != 0 ]; then
  echo "Usage: rem-switch-home" >&2
  exit 2
fi

# Version (27.05.YYYYMMDD.<short rev>) and full revision of nixpkgs: the running system's and the
# one this build would use.
running=$(nixos-version --json | jq -r '"\(.nixosVersion // "") \(.nixpkgsRevision // "")"')
target=$(nix eval --json "${override[@]}" ".#nixosConfigurations.$hostName.config.system.nixos" \
  --apply 'n: { inherit (n) version; revision = n.revision or null; }' |
  jq -r '"\(.version // "") \(.revision // "")"')
read -r running_version running_rev <<<"$running"
read -r target_version target_rev <<<"$target"

if [ -z "$running_rev" ] || [ "$running_rev" != "$target_rev" ]; then
  running_date=$(cut -d. -f3 <<<"$running_version")
  target_date=$(cut -d. -f3 <<<"$target_version")
  if [ -n "$running_rev" ] && [ -n "$target_rev" ] &&
    [[ $running_date =~ ^[0-9]{8}$ && $target_date =~ ^[0-9]{8}$ ]] &&
    [ "$running_date" -lt "$target_date" ]; then
    echo ">>> The system runs nixpkgs $running_version and your repo builds $target_version:"
    echo ">>> applying the system first (rem-switch)."
    exec rem-switch
  fi
  echo "rem-switch-home: the system runs nixpkgs ${running_version:-unknown} and your repo builds" \
    "${target_version:-unknown}; the home config must not run ahead of the system or behind it." >&2
  echo "rem-switch-home: run rem-update for the latest rem, or rem-switch to apply your repo's" \
    "system." >&2
  exit 1
fi

echo ">>> nh home switch" && nh home switch -c "$user@$hostName" "${override[@]}"
