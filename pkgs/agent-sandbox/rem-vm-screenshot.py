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

if len(sys.argv) == 2:
    if not sys.argv[1] or sys.argv[1].endswith(os.sep):
        print("rem-vm-screenshot: output path must be a file, not a directory.", file=sys.stderr)
        sys.exit(2)
    out_path = os.path.abspath(sys.argv[1])
    if os.path.isdir(out_path):
        print(f"rem-vm-screenshot: {out_path} is a directory.", file=sys.stderr)
        sys.exit(2)
else:
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    now = datetime.datetime.now()
    name = f"screenshot-{now.strftime('%Y%m%d-%H%M%S')}-{now.microsecond // 1000:03d}.png"
    out_path = os.path.join(cache, "rem-vm", name)

sock_path = os.path.join(os.environ["XDG_RUNTIME_DIR"], "agent-vm", "vm.sock")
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

out_dir = os.path.dirname(out_path)
os.makedirs(out_dir, exist_ok=True)
fd, tmp = tempfile.mkstemp(dir=out_dir, suffix=".tmp")
try:
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.chmod(tmp, 0o644)
    os.replace(tmp, out_path)
except Exception:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
print(out_path)
