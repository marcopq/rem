# rem-switch-boot: make the user's repo the system for the next boot (root: Omarchy's password
# prompt), then apply the home config now.
# Usage: rem-switch-boot
# For updates (rem-update uses it): nothing in the running system restarts. A live switch to a new
# nixpkgs restarted WirePlumber and left Bluetooth headphones with only HFP (rem#14). The home
# config runs the new nixpkgs before the system does; a home package that breaks with that belongs
# in os/. Builds the rem the user's flake.lock pins, or $REM_REPO's checkout (lib/repos.sh). Set by
# default.nix: $hostName, $user.
if [ $# != 0 ]; then
  echo "Usage: rem-switch-boot (rem-switch applies the system now)" >&2
  exit 2
fi
# Nothing to do for the system (and no password) when the one the repo builds already runs and is
# the boot default. A system registered but not running yet (a pending reboot, an interrupted
# update) is still done again, so its boot entry is rewritten.
toplevel=$(nix eval --raw "${override[@]}" \
  ".#nixosConfigurations.$hostName.config.system.build.toplevel.outPath")
if [ "$toplevel" = "$(readlink -f /run/current-system)" ] &&
  [ "$toplevel" = "$(readlink -f /nix/var/nix/profiles/system)" ]; then
  echo ">>> The system is unchanged."
else
  echo ">>> nh os boot" && nh os boot -H "$hostName" "${override[@]}"
fi
echo ">>> nh home switch" && nh home switch -c "$user@$hostName" "${override[@]}"
if [ "$(readlink -f /nix/var/nix/profiles/system)" != "$(readlink -f /run/current-system)" ]; then
  echo ">>> Reboot to run the new system."
fi
