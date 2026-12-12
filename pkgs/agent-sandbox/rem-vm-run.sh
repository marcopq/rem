# rem-vm-run: inside the agent sandbox, fetch the running VM's ephemeral SSH key from the host
# daemon (agent-vmd) and connect directly over 127.0.0.1.
# Usage: rem-vm-run [command...]
# Set REM_VM_USER to connect as another user (default: root).
vm_user="${REM_VM_USER:-root}"
if [[ ! "$vm_user" =~ ^[a-zA-Z0-9_][a-zA-Z0-9._-]*$ ]]; then
  echo "rem-vm-run: invalid REM_VM_USER '$vm_user'." >&2
  exit 2
fi

sock_path="${XDG_RUNTIME_DIR:?}/agent-vm/vm.sock"
key_file="$XDG_RUNTIME_DIR/rem-vm-key"

vm_port=$(
  python3 - "$sock_path" "$key_file" <<'PY'
import os
import re
import socket
import sys
import tempfile

sock_path, key_file = sys.argv[1], sys.argv[2]
try:
    s = socket.socket(socket.AF_UNIX)
    s.connect(sock_path)
except OSError as e:
    print(f"rem-vm-run: cannot reach host VM daemon ({sock_path}): {e}", file=sys.stderr)
    sys.exit(1)

with s:
    s.sendall(b"key\n")
    reply = s.makefile("rb")
    status = reply.readline().decode("utf-8", errors="replace").strip()
    data = reply.read() if status.startswith("ok ") else b""

if not status.startswith("ok ") or not data:
    msg = status[7:] if status.startswith("error: ") else (status or "bad reply from host")
    print(f"rem-vm-run: {msg}", file=sys.stderr)
    sys.exit(1)

port = status[3:]
if not re.fullmatch(r"[1-9][0-9]*", port):
    print(f"rem-vm-run: invalid port from host: {port}", file=sys.stderr)
    sys.exit(1)

fd, tmp = tempfile.mkstemp(dir=os.path.dirname(key_file), prefix=".rem-vm-key.")
try:
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.chmod(tmp, 0o600)
    os.replace(tmp, key_file)
except Exception:
    try:
        os.unlink(tmp)
    except OSError:
        pass
    raise
print(port)
PY
)

ssh_opts=(
  -F /dev/null
  -i "$key_file"
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o LogLevel=ERROR
  -o ConnectTimeout=5
  -o ServerAliveInterval=5
  -o ServerAliveCountMax=2
  -p "$vm_port"
)

if [ $# -eq 0 ]; then
  exec ssh "${ssh_opts[@]}" -- "$vm_user@127.0.0.1"
fi

if [ $# -eq 1 ]; then
  cmd=$1
else
  printf -v cmd '%q ' "$@"
fi
b64=$(printf '%s' "$cmd" | base64 -w0)
exec ssh "${ssh_opts[@]}" -- "$vm_user@127.0.0.1" "bash -c 'eval \"\$(printf %s $b64 | base64 -d)\"'"
