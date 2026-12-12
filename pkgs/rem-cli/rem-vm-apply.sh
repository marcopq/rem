# rem-vm-apply: rebuild this host's VM config and switch the running VM live.
# Usage: rem-vm-apply
# Builds the user's repo with the rem its flake.lock pins, or $REM_REPO's checkout (lib/repos.sh).
# Set by default.nix: $hostName, $fallbackVmRun.
if [ $# != 0 ]; then
  echo "Usage: rem-vm-apply" >&2
  exit 2
fi

# Append host rem-vm-run as a fallback so agent-sandbox's wrapper takes precedence inside the
# sandbox while standalone host calls still find rem-vm-run.
export PATH="$PATH:$fallbackVmRun"

if ! err=$(REM_VM_USER=root rem-vm-run true 2>&1); then
  if [ -n "$err" ]; then
    echo "$err" >&2
  else
    echo "rem-vm-apply: no VM is running. Start one with rem-vm-start or rem-vm-open." >&2
  fi
  exit 1
fi

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
link_args=(--out-link "$state_dir/result-toplevel")
if [ -n "${AGENT_SANDBOX_CONFIG:-}" ]; then
  # Inside the sandbox $HOME is bind-mounted over the user's path, so nix-daemon on the host would
  # record a dangling GC root pointing at the host's $HOME.
  link_args=(--no-link)
fi

echo ">>> Building VM configuration for $hostName..."
toplevel=$(nix build "${override[@]}" "${link_args[@]}" --print-out-paths \
  ".#nixosConfigurations.$hostName.config.virtualisation.vmVariant.system.build.toplevel")

echo ">>> Registering closure metadata in the VM..."
mapfile -t closure < <(nix-store -qR "$toplevel")
nix-store --dump-db "${closure[@]}" | REM_VM_USER=root rem-vm-run nix-store --load-db

echo ">>> Switching running VM to $toplevel..."
# `test` activates the system and Home Manager live without installing a bootloader (the VM boots
# directly via QEMU -kernel and has no /boot partition).
REM_VM_USER=root rem-vm-run "$toplevel/bin/switch-to-configuration" test
