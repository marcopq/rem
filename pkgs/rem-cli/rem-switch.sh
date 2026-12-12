# rem-switch: apply the user's repo: the system (root: Omarchy's password prompt), then the home
# config.
# Usage: rem-switch
# rem-switch-home applies only the home config. Builds the rem the user's flake.lock pins, or
# $REM_REPO's checkout (lib/repos.sh). Set by default.nix: $hostName, $user.
if [ $# != 0 ]; then
  echo "Usage: rem-switch (rem-switch-home applies only the home config)" >&2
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
  echo ">>> nh os switch" && nh os switch -H "$hostName" "${override[@]}"
fi
echo ">>> nh home switch" && nh home switch -c "$user@$hostName" "${override[@]}"
