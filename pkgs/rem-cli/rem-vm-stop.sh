# rem-vm-stop: shut down the running VM and remove its temporary disk and SSH key.
# Usage: rem-vm-stop
# Keeps serial.log, run.log and screenshots until the next VM start.
if [ $# != 0 ]; then
  echo "Usage: rem-vm-stop" >&2
  exit 2
fi

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"

cleanup_runtime() {
  rm -f "$state_dir/disk.qcow2" "$state_dir/key" "$state_dir/key.pub" \
    "$state_dir/pid" "$state_dir/qmp.sock" "$state_dir/result" "$state_dir/result-toplevel" \
    "$state_dir/.agent-owned"
}

pid=""
if [ -f "$pid_file" ]; then
  pid=$(cat "$pid_file")
fi

unit_active=0
if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet rem-vm.service 2>/dev/null; then
  unit_active=1
fi

if [[ ! "$pid" =~ ^[1-9][0-9]*$ ]] || ! kill -0 "$pid" 2>/dev/null; then
  if [ "$unit_active" = "1" ]; then
    echo ">>> Stopping rem-vm.service..."
    systemctl --user stop rem-vm.service 2>/dev/null || true
    systemctl --user reset-failed rem-vm.service 2>/dev/null || true
    cleanup_runtime
    echo ">>> VM stopped."
    exit 0
  fi
  cleanup_runtime
  echo ">>> No VM is running."
  exit 0
fi

echo ">>> Stopping VM (pid $pid)..."
timeout 10 env REM_VM_USER=root rem-vm-run poweroff </dev/null >/dev/null 2>&1 || true

for _ in $(seq 1 30); do
  if ! kill -0 "$pid" 2>/dev/null; then
    break
  fi
  sleep 0.5
done

if kill -0 "$pid" 2>/dev/null; then
  if [ "$unit_active" = "1" ]; then
    systemctl --user stop rem-vm.service 2>/dev/null || true
  fi
  kill -TERM -- -"$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
  for _ in $(seq 1 10); do
    if ! kill -0 "$pid" 2>/dev/null; then
      break
    fi
    sleep 0.5
  done
fi

if kill -0 "$pid" 2>/dev/null; then
  kill -KILL -- -"$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
fi
systemctl --user reset-failed rem-vm.service 2>/dev/null || true

cleanup_runtime
echo ">>> VM stopped."
