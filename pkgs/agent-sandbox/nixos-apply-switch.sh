# nixos-apply-switch: root part of nixos-apply, run with pkexec: the same two steps
# nixos-rebuild switch ends with (register the generation, activate it), with the running system's
# nix. systemd-run keeps it going if the prompt or the session goes away. pkexec clears the
# environment: absolute paths only (writeShellApplication sets PATH itself).
# Usage: nixos-apply-switch <system generation>

exec systemd-run --collect --quiet --pipe --wait --service-type=exec \
  --unit=nixos-apply-switch "$(command -v bash)" -c \
  '/run/current-system/sw/bin/nix-env -p /nix/var/nix/profiles/system --set "$1" && exec "$1"/bin/switch-to-configuration switch' \
  nixos-apply-switch "$1"
