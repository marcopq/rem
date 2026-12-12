# rem-vm-apply: rebuild this host's VM config and switch the running VM live.
# Usage: rem-vm-apply
# Builds the user's repo with the rem its flake.lock pins, or $REM_REPO's checkout (lib/repos.sh).
# Set by default.nix: $hostName.
if [ $# != 0 ]; then
  echo "Usage: rem-vm-apply" >&2
  exit 2
fi

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"

if [ ! -f "$pid_file" ] || ! kill -0 "$(cat "$pid_file")" 2>/dev/null; then
  echo "rem-vm-apply: no VM is running. Start one with rem-vm-start or rem-vm-open." >&2
  exit 1
fi

echo ">>> Building VM configuration for $hostName..."
toplevel=$(nix build "${override[@]}" --no-link --print-out-paths \
  ".#nixosConfigurations.$hostName.config.virtualisation.vmVariant.system.build.toplevel")

echo ">>> Switching running VM to $toplevel..."
# `test` activates the system and Home Manager live without installing a bootloader (the VM boots
# directly via QEMU -kernel and has no /boot partition).
rem-vm-run "$toplevel/bin/switch-to-configuration" test
