# rem-switch-boot: build the NixOS system from the user's repo and make it the default boot entry,
# without changing the running system; then build and activate their Home Manager config.
# Usage: rem-switch-boot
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
