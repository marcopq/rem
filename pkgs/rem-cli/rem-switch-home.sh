# rem-switch-home: apply the user's home config (Home Manager, no password); when the system is
# older than the one the repo builds, set it for the next boot first (rem-switch-boot).
# Usage: rem-switch-home
# Home Manager and the system are built from one nixpkgs, so the home config must match the system
# that runs or the one it boots next (rem-update sets updates for the next boot); it must not run
# ahead of both (after a `git pull` that brought a newer flake.lock, say). It never lowers the
# system: when it is newer, or their order is unknown, it stops. Builds the rem the user's
# flake.lock pins, or $REM_REPO's checkout (lib/repos.sh). Set by default.nix: $hostName, $user.
if [ $# != 0 ]; then
  echo "Usage: rem-switch-home" >&2
  exit 2
fi

# Version (27.05.YYYYMMDD.<short rev>) and full revision of nixpkgs, from a system's nixos-version.
nixpkgs_of() {
  "$1" --json 2>/dev/null | jq -r '"\(.nixosVersion // "") \(.nixpkgsRevision // "")"' || echo " "
}
# The running system's, the one it boots next and the one this build would use.
read -r running_version running_rev <<<"$(nixpkgs_of /run/current-system/sw/bin/nixos-version)"
read -r next_version next_rev <<<"$(nixpkgs_of /nix/var/nix/profiles/system/sw/bin/nixos-version)"
target=$(nix eval --json "${override[@]}" ".#nixosConfigurations.$hostName.config.system.nixos" \
  --apply 'n: { inherit (n) version; revision = n.revision or null; }' |
  jq -r '"\(.version // "") \(.revision // "")"')
read -r target_version target_rev <<<"$target"

# Whether a system's nixpkgs revision ($1) is the build's.
same() { [ -n "$target_rev" ] && [ "$1" = "$target_rev" ]; }
# Whether a system's nixpkgs ($1 version, $2 revision) is known and older than the build's.
older() {
  local date target_date
  date=$(cut -d. -f3 <<<"$1")
  target_date=$(cut -d. -f3 <<<"$target_version")
  [ -n "$2" ] && [ -n "$target_rev" ] &&
    [[ $date =~ ^[0-9]{8}$ && $target_date =~ ^[0-9]{8}$ ]] && [ "$date" -lt "$target_date" ]
}

if ! same "$running_rev" && ! same "$next_rev"; then
  if older "$running_version" "$running_rev" && older "$next_version" "$next_rev"; then
    echo ">>> The system runs nixpkgs $running_version and your repo builds $target_version:"
    echo ">>> setting the system for the next boot first (rem-switch-boot)."
    exec rem-switch-boot
  fi
  echo "rem-switch-home: the system runs nixpkgs ${running_version:-unknown} (next boot:" \
    "${next_version:-unknown}) and your repo builds ${target_version:-unknown}; the home config" \
    "must match one of the two." >&2
  echo "rem-switch-home: run rem-update for the latest rem, or rem-switch-boot to set your repo's" \
    "system for the next boot." >&2
  exit 1
fi

echo ">>> nh home switch" && nh home switch -c "$user@$hostName" "${override[@]}"
