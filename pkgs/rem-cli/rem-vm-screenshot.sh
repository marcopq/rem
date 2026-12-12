# rem-vm-screenshot: capture the VM screen via QMP and print the PNG path.
# Usage: rem-vm-screenshot [output.png]
if [ $# -gt 1 ]; then
  echo "Usage: rem-vm-screenshot [output.png]" >&2
  exit 2
fi

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"
qmp_sock="$state_dir/qmp.sock"

pid=""
if [ -f "$pid_file" ]; then
  pid=$(cat "$pid_file")
fi
if [[ ! "$pid" =~ ^[1-9][0-9]*$ ]] || ! kill -0 "$pid" 2>/dev/null; then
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
  out="$state_dir/screenshot-$(date +%Y%m%d-%H%M%S-%3N).png"
fi

python3 - "$qmp_sock" "$out" <<'PY'
import json
import socket
import sys

sock_path, out_path = sys.argv[1], sys.argv[2]


def read_response(f):
    while True:
        line = f.readline()
        if not line:
            sys.stderr.write("rem-vm-screenshot: QMP connection closed unexpectedly.\n")
            sys.exit(1)
        msg = json.loads(line)
        if "event" in msg:
            continue
        if "error" in msg:
            sys.stderr.write(f"rem-vm-screenshot: QMP error: {msg['error']}\n")
            sys.exit(1)
        if "return" in msg:
            return msg


with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
    s.settimeout(10)
    s.connect(sock_path)
    f = s.makefile("rw", encoding="utf-8")
    if not f.readline():
        sys.stderr.write("rem-vm-screenshot: missing QMP greeting.\n")
        sys.exit(1)
    for cmd in (
        {"execute": "qmp_capabilities"},
        {"execute": "screendump", "arguments": {"filename": out_path, "format": "png"}},
    ):
        f.write(json.dumps(cmd) + "\n")
        f.flush()
        read_response(f)
PY

echo "$out"
