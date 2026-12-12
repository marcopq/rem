# rem-vm-stop: inside the agent sandbox, ask the host (agent-vmd) to stop the sandbox-owned VM.
# Usage: rem-vm-stop
import os
import socket
import sys

if len(sys.argv) != 1:
    print("Usage: rem-vm-stop", file=sys.stderr)
    sys.exit(2)

sock_path = os.path.join(os.environ["XDG_RUNTIME_DIR"], "agent-vm", "vm.sock")
try:
    s = socket.socket(socket.AF_UNIX)
    s.connect(sock_path)
except OSError as e:
    print(f"rem-vm-stop: cannot reach host VM daemon ({sock_path}): {e}", file=sys.stderr)
    sys.exit(1)

with s:
    s.sendall(b"stop\n")
    reply = s.makefile("r", encoding="utf-8", errors="replace")
    for raw in reply:
        line = raw.rstrip("\r\n")
        if line.startswith("log: "):
            print(line[5:], flush=True)
        elif line == "ok":
            sys.exit(0)
        elif line.startswith("error: "):
            print(f"rem-vm-stop: {line[7:]}", file=sys.stderr)
            sys.exit(1)
        elif line:
            print(f"rem-vm-stop: unexpected reply: {line}", file=sys.stderr)
            sys.exit(1)

print("rem-vm-stop: host VM daemon closed connection unexpectedly.", file=sys.stderr)
sys.exit(1)
