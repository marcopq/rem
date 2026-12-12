# rem-vm-run: run a command in the running VM over SSH (or open an interactive root shell).
# Usage: rem-vm-run [command...]
# Set REM_VM_USER to connect as another user (default: root). Set by default.nix: $vmPort.
state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"
key_file="$state_dir/key"

pid=""
if [ -f "$pid_file" ]; then
  pid=$(cat "$pid_file")
fi
if [[ ! "$pid" =~ ^[1-9][0-9]*$ ]] || ! kill -0 "$pid" 2>/dev/null; then
  echo "rem-vm-run: no VM is running. Start one with rem-vm-start or rem-vm-open." >&2
  exit 1
fi
if [ ! -f "$key_file" ]; then
  echo "rem-vm-run: missing SSH key at $key_file." >&2
  exit 1
fi

vm_user="${REM_VM_USER:-root}"
if [[ ! "$vm_user" =~ ^[a-zA-Z0-9_][a-zA-Z0-9._-]*$ ]]; then
  echo "rem-vm-run: invalid REM_VM_USER '$vm_user'." >&2
  exit 2
fi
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
  -p "$vmPort"
)

if [ $# -eq 0 ]; then
  exec ssh "${ssh_opts[@]}" -- "$vm_user@127.0.0.1"
fi

if [ $# -eq 1 ]; then
  cmd=$1
else
  printf -v cmd '%q ' "$@"
fi
# Shell-agnostic transport (base64 has no quotes or backslashes, so both fish and bash login
# shells pass it untouched to bash -c) while leaving SSH stdin intact for piped commands.
b64=$(printf '%s' "$cmd" | base64 -w0)
exec ssh "${ssh_opts[@]}" -- "$vm_user@127.0.0.1" "bash -c 'eval \"\$(printf %s $b64 | base64 -d)\"'"
