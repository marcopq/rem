# rem-vm-start: inside the agent sandbox, ask the host (agent-vmd) to start the VM from the
# host's trusted config. Use rem-vm-apply afterwards to test the sandbox's own changes live.
# Usage: rem-vm-start
import os
import socket
import sys

if len(sys.argv) != 1:
    print("Usage: rem-vm-start", file=sys.stderr)
    sys.exit(2)

sock_path = os.path.join(os.environ["XDG_RUNTIME_DIR"], "agent-vm", "vm.sock")
try:
    s = socket.socket(socket.AF_UNIX)
    s.connect(sock_path)
except OSError as e:
    print(f"rem-vm-start: cannot reach host VM daemon ({sock_path}): {e}", file=sys.stderr)
    sys.exit(1)

with s:
    s.sendall(b"start\n")
    reply = s.makefile("r", encoding="utf-8", errors="replace")
    for raw in reply:
        line = raw.rstrip("\r\n")
        if line.startswith("log: "):
            print(line[5:], flush=True)
        elif line == "ok":
            sys.exit(0)
        elif line.startswith("error: "):
            print(f"rem-vm-start: {line[7:]}", file=sys.stderr)
            sys.exit(1)
        elif line:
            print(f"rem-vm-start: unexpected reply: {line}", file=sys.stderr)
            sys.exit(1)

print("rem-vm-start: host VM daemon closed connection unexpectedly.", file=sys.stderr)
sys.exit(1)
