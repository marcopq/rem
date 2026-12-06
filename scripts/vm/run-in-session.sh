#!/usr/bin/env bash
# Runs a bash command in the test VM over SSH with the Hyprland session's environment
# (Wayland display, Hyprland socket, session D-Bus), as if typed in a terminal inside the VM.
#   scripts/vm/run-in-session.sh 'hyprctl monitors'
set -euo pipefail
SSH_HOST="${SSH_HOST:-nixos-vm}"
ssh "$SSH_HOST" bash -s <<SCRIPT
set -euo pipefail
pid=\$(pgrep -u "\$USER" -f '^Hyprland( |$)' | head -n 1)
[[ -n \$pid ]] || { echo "No Hyprland session in the VM" >&2; exit 1; }
while IFS= read -r -d '' var; do
    case "\$var" in
    WAYLAND_DISPLAY=* | DISPLAY=* | XAUTHORITY=* | DBUS_SESSION_BUS_ADDRESS=* | XDG_RUNTIME_DIR=* | XDG_SESSION_TYPE=* | \
        XDG_CURRENT_DESKTOP=* | XDG_SESSION_DESKTOP=* | HYPRLAND_INSTANCE_SIGNATURE=*) export "\$var" ;;
    esac
done </proc/\$pid/environ
$*
SCRIPT
