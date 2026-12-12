# rem-vm-screenshot: capture the VM screen via QMP and print the PNG path.
# Usage: rem-vm-screenshot [output.png]
if [ $# -gt 1 ]; then
  echo "Usage: rem-vm-screenshot [output.png]" >&2
  exit 2
fi

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"
qmp_sock="$state_dir/qmp.sock"

if [ ! -f "$pid_file" ] || ! kill -0 "$(cat "$pid_file")" 2>/dev/null; then
  echo "rem-vm-screenshot: no VM is running. Start one with rem-vm-start or rem-vm-open." >&2
  exit 1
fi
if [ ! -S "$qmp_sock" ]; then
  echo "rem-vm-screenshot: QMP socket not found at $qmp_sock." >&2
  exit 1
fi

if [ $# -eq 1 ]; then
  out=$(realpath -m -- "$1")
  mkdir -p "$(dirname "$out")"
else
  out="$state_dir/screenshot-$(date +%Y%m%d-%H%M%S).png"
fi

python3 - "$qmp_sock" "$out" <<'PY'
import json
import socket
import sys

sock_path, out_path = sys.argv[1], sys.argv[2]
with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
    s.settimeout(10)
    s.connect(sock_path)
    f = s.makefile("rw", encoding="utf-8")
    f.readline()  # QMP greeting
    for cmd in (
        {"execute": "qmp_capabilities"},
        {"execute": "screendump", "arguments": {"filename": out_path, "format": "png"}},
    ):
        f.write(json.dumps(cmd) + "\n")
        f.flush()
        resp = json.loads(f.readline())
        if "error" in resp:
            sys.stderr.write(f"rem-vm-screenshot: QMP error: {resp['error']}\n")
            sys.exit(1)
PY

echo "$out"
