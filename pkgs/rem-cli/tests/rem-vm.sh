# Offline regression tests for rem-vm-* commands.
set -euo pipefail

export XDG_CACHE_HOME="$PWD/cache"
state_dir="$XDG_CACHE_HOME/rem-vm"
mkdir -p "$state_dir"

# 1. MainPID=0 must never be treated as a live VM (kill -0 0 / kill -9 0 hits the caller's process
# group).
echo 0 >"$state_dir/pid"
: >"$state_dir/key"
if rem-vm-run true 2>/dev/null; then
  echo "FAIL: rem-vm-run accepted pid=0" >&2
  exit 1
fi
if rem-vm-screenshot 2>/dev/null; then
  echo "FAIL: rem-vm-screenshot accepted pid=0" >&2
  exit 1
fi
out=$(rem-vm-stop)
if [[ "$out" != *"No VM is running"* ]]; then
  echo "FAIL: rem-vm-stop did not treat pid=0 as stopped: $out" >&2
  exit 1
fi
if [ -e "$state_dir/pid" ]; then
  echo "FAIL: rem-vm-stop did not remove stale pid=0" >&2
  exit 1
fi

# 2. rem-vm-screenshot must skip asynchronous QMP events before reading the command response, and
# fail cleanly on QMP errors.
echo "$$" >"$state_dir/pid"
qmp_sock="$state_dir/qmp.sock"
python3 - "$qmp_sock" <<'PY' &
import json
import os
import socket
import sys

sock_path = sys.argv[1]
if os.path.exists(sock_path):
    os.unlink(sock_path)
srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
srv.bind(sock_path)
srv.listen(2)

# Connection 1: async events interleaved before both command responses.
conn, _ = srv.accept()
f = conn.makefile("rw", encoding="utf-8")
f.write(json.dumps({"QMP": {"version": {}}}) + "\n")
f.flush()
json.loads(f.readline())  # qmp_capabilities
f.write(json.dumps({"event": "NIC_RX_FILTER_CHANGED", "data": {}}) + "\n")
f.write(json.dumps({"return": {}}) + "\n")
f.flush()
req = json.loads(f.readline())  # screendump
assert req["execute"] == "screendump"
f.write(json.dumps({"event": "RTC_CHANGE", "data": {}}) + "\n")
with open(req["arguments"]["filename"], "wb") as out:
    out.write(b"\x89PNG\r\n\x1a\n")
f.write(json.dumps({"return": {}}) + "\n")
f.flush()
conn.close()

# Connection 2: QMP error after async event.
conn, _ = srv.accept()
f = conn.makefile("rw", encoding="utf-8")
f.write(json.dumps({"QMP": {"version": {}}}) + "\n")
f.flush()
json.loads(f.readline())
f.write(json.dumps({"return": {}}) + "\n")
f.flush()
json.loads(f.readline())
f.write(json.dumps({"event": "VSERPORT_CHANGE", "data": {}}) + "\n")
f.write(json.dumps({"error": {"class": "GenericError", "desc": "boom"}}) + "\n")
f.flush()
conn.close()
srv.close()
PY
server_pid=$!

for _ in $(seq 1 50); do
  [ -S "$qmp_sock" ] && break
  sleep 0.05
done

shot=$(rem-vm-screenshot "$PWD/out.png")
if [ "$shot" != "$PWD/out.png" ] || [ ! -s "$shot" ]; then
  echo "FAIL: rem-vm-screenshot did not write PNG after async QMP events" >&2
  exit 1
fi
if rem-vm-screenshot "$PWD/err.png" 2>/dev/null; then
  echo "FAIL: rem-vm-screenshot ignored QMP error" >&2
  exit 1
fi

wait "$server_pid"

# 3. rem-vm-run must reject unsafe REM_VM_USER values (e.g. ssh option injection).
: >"$state_dir/key"
if REM_VM_USER=-oProxyCommand=evil rem-vm-run true 2>/dev/null; then
  echo "FAIL: rem-vm-run accepted unsafe REM_VM_USER" >&2
  exit 1
fi

# 4. rem-vm-apply must prefer an earlier rem-vm-run on PATH (e.g. agent-sandbox.inside) over its
# bundled host fallback.
mkdir -p "$PWD/override-bin" "$PWD/fake-repo"
cat >"$PWD/override-bin/rem-vm-run" <<EOF
#!/bin/sh
echo "\$REM_VM_USER \$*" >"$PWD/override-called.txt"
exit 1
EOF
chmod +x "$PWD/override-bin/rem-vm-run"
if NH_FLAKE="$PWD/fake-repo" PATH="$PWD/override-bin:$PATH" REM_VM_USER=marco rem-vm-apply 2>/dev/null; then
  echo "FAIL: rem-vm-apply succeeded when mock rem-vm-run failed" >&2
  exit 1
fi
if [ ! -f "$PWD/override-called.txt" ] || [ "$(cat "$PWD/override-called.txt")" != "root true" ]; then
  echo "FAIL: rem-vm-apply did not prefer PATH rem-vm-run with REM_VM_USER=root" >&2
  exit 1
fi
