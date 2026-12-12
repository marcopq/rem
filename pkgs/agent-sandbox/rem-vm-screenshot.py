# rem-vm-screenshot: inside the agent sandbox, ask the host (agent-vmd) for a screenshot of the
# running sandbox-owned VM and save the PNG inside the sandbox.
# Usage: rem-vm-screenshot [output.png]
import datetime
import os
import socket
import sys
import tempfile

if len(sys.argv) > 2:
    print("Usage: rem-vm-screenshot [output.png]", file=sys.stderr)
    sys.exit(2)

sock_path = os.path.join(os.environ["XDG_RUNTIME_DIR"], "vm.sock")
try:
    s = socket.socket(socket.AF_UNIX)
    s.connect(sock_path)
except OSError as e:
    print(f"rem-vm-screenshot: cannot reach host VM daemon ({sock_path}): {e}", file=sys.stderr)
    sys.exit(1)

with s:
    s.sendall(b"screenshot\n")
    reply = s.makefile("rb")
    status = reply.readline().decode("utf-8", errors="replace").strip()
    data = reply.read() if status == "ok" else b""

if status != "ok" or not data:
    msg = status[7:] if status.startswith("error: ") else (status or "bad reply from host")
    print(f"rem-vm-screenshot: {msg}", file=sys.stderr)
    sys.exit(1)

if len(sys.argv) == 2:
    out_path = os.path.abspath(sys.argv[1])
else:
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    now = datetime.datetime.now()
    name = f"screenshot-{now.strftime('%Y%m%d-%H%M%S')}-{now.microsecond // 1000:03d}.png"
    out_path = os.path.join(cache, "rem-vm", name)

out_dir = os.path.dirname(out_path)
os.makedirs(out_dir, exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=out_dir, suffix=".tmp")
with os.fdopen(fd, "wb") as f:
    f.write(data)
os.chmod(tmp, 0o644)
os.replace(tmp, out_path)
print(out_path)
