# systemctl: the system's systemctl, for the agent sandbox. With XDG_RUNTIME_DIR set, `systemctl
# --user` only tries systemd's private socket ($XDG_RUNTIME_DIR/systemd/private), which the sandbox
# does not have; without it, it talks to the session bus, which the sandbox filters: only listing
# units and reading their state (`list-units`, `status <unit>`) get through.
# Usage: systemctl [args...]
exec env -u XDG_RUNTIME_DIR /run/current-system/sw/bin/systemctl "$@"
