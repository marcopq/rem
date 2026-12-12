# rem-vm-run: run a command in the running VM over SSH (or open an interactive root shell).
# Usage: rem-vm-run [command...]
# Set REM_VM_USER to connect as another user (default: root). Set by default.nix: $vmPort.
state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"
key_file="$state_dir/key"

if [ ! -f "$pid_file" ] || ! kill -0 "$(cat "$pid_file")" 2>/dev/null; then
  echo "rem-vm-run: no VM is running. Start one with rem-vm-start or rem-vm-open." >&2
  exit 1
fi
if [ ! -f "$key_file" ]; then
  echo "rem-vm-run: missing SSH key at $key_file." >&2
  exit 1
fi

vm_user="${REM_VM_USER:-root}"
ssh_opts=(
  -F /dev/null
  -i "$key_file"
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -o LogLevel=ERROR
  -o ConnectTimeout=5
  -p "$vmPort"
)

if [ $# -eq 0 ]; then
  exec ssh "${ssh_opts[@]}" "$vm_user@127.0.0.1"
elif [ $# -eq 1 ]; then
  exec ssh "${ssh_opts[@]}" "$vm_user@127.0.0.1" "$1"
else
  printf -v remote_cmd '%q ' "$@"
  exec ssh "${ssh_opts[@]}" "$vm_user@127.0.0.1" "$remote_cmd"
fi
