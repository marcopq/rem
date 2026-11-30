#!/usr/bin/env bash
# Runs a bash command in the test VM over SSH with the Plasma session's environment
# (Wayland display + session D-Bus), as if typed in a Konsole inside the VM.
#   scripts/vm/run-in-session.sh 'kreadconfig6 --file kdeglobals --group General --key ColorScheme'
set -euo pipefail
SSH_HOST="${SSH_HOST:-nixos-vm}"
ssh "$SSH_HOST" bash -s <<SCRIPT
set -euo pipefail
pid=\$(pgrep -u "\$USER" -f '/bin/plasmashell([[:space:]]|$)' | head -n 1)
[[ -n \$pid ]] || { echo "No Plasma session in the VM" >&2; exit 1; }
while IFS= read -r -d '' var; do
    case "\$var" in
    WAYLAND_DISPLAY=* | DISPLAY=* | XAUTHORITY=* | DBUS_SESSION_BUS_ADDRESS=* | XDG_RUNTIME_DIR=* | XDG_SESSION_TYPE=* | \
        XDG_CURRENT_DESKTOP=* | XDG_SESSION_DESKTOP=* | KDE_FULL_SESSION=* | QT_QPA_PLATFORM=*) export "\$var" ;;
    esac
done </proc/\$pid/environ
$*
SCRIPT
