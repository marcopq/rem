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
    "$state_dir/pid" "$state_dir/qmp.sock" "$state_dir/result"
}

if [ ! -f "$pid_file" ]; then
  cleanup_runtime
  echo ">>> No VM is running."
  exit 0
fi

pid=$(cat "$pid_file")
if ! kill -0 "$pid" 2>/dev/null; then
  cleanup_runtime
  echo ">>> No VM is running (cleaned up stale state)."
  exit 0
fi

echo ">>> Stopping VM (pid $pid)..."
rem-vm-run poweroff 2>/dev/null || true

for _ in $(seq 1 30); do
  if ! kill -0 "$pid" 2>/dev/null; then
    break
  fi
  sleep 0.5
done

if kill -0 "$pid" 2>/dev/null; then
  systemctl --user stop rem-vm.service 2>/dev/null || true
  kill "$pid" 2>/dev/null || true
  for _ in $(seq 1 10); do
    if ! kill -0 "$pid" 2>/dev/null; then
      break
    fi
    sleep 0.5
  done
fi

if kill -0 "$pid" 2>/dev/null; then
  kill -9 "$pid" 2>/dev/null || true
fi
systemctl --user reset-failed rem-vm.service 2>/dev/null || true

cleanup_runtime
echo ">>> VM stopped."
