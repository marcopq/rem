# Shared launch body appended by default.nix to rem-vm-start and rem-vm-open.
# Expects from default.nix: $hostName, $vmPort, $vmMinMemMiB, $headless (1 or 0), and lib/repos.sh.
if [ $# != 0 ]; then
  if [ "$headless" = "1" ]; then
    echo "Usage: rem-vm-start" >&2
  else
    echo "Usage: rem-vm-open" >&2
  fi
  exit 2
fi

state_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rem-vm"
pid_file="$state_dir/pid"

if [ -f "$pid_file" ]; then
  old_pid=$(cat "$pid_file")
  if kill -0 "$old_pid" 2>/dev/null; then
    echo "rem-vm: a VM is already running (pid $old_pid). Use rem-vm-apply or rem-vm-stop." >&2
    exit 1
  fi
fi

mem_avail_kb=0
while read -r key val _; do
  if [ "$key" = "MemAvailable:" ]; then
    mem_avail_kb=$val
    break
  fi
done </proc/meminfo
mem_avail_mib=$((mem_avail_kb / 1024))
if [ "$mem_avail_mib" -lt "$vmMinMemMiB" ]; then
  echo "rem-vm: need at least ${vmMinMemMiB} MiB of available memory (have ${mem_avail_mib} MiB)." >&2
  exit 1
fi

if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
  echo ">>> Warning: /dev/kvm is not accessible; QEMU will fall back to slow software emulation." >&2
fi

rm -rf "$state_dir"
mkdir -p "$state_dir"
ssh-keygen -q -t ed25519 -N "" -f "$state_dir/key"

echo ">>> Building VM for $hostName..."
nix build "${override[@]}" --out-link "$state_dir/result" \
  ".#nixosConfigurations.$hostName.config.system.build.vm"

export NIX_DISK_IMAGE="$state_dir/disk.qcow2"
qemu_args=(
  -fw_cfg "name=opt/rem-vm-ssh-key,file=$state_dir/key.pub"
  -qmp "unix:$state_dir/qmp.sock,server=on,wait=off"
  -serial "file:$state_dir/serial.log"
)

if [ "$headless" = "1" ]; then
  qemu_args+=(-device virtio-gpu-pci -display none)
  echo ">>> Starting VM in the background..."
  if command -v systemd-run >/dev/null 2>&1 && systemctl --user is-active default.target >/dev/null 2>&1; then
    systemctl --user reset-failed rem-vm.service 2>/dev/null || true
    systemd-run --user --unit=rem-vm --collect --quiet \
      --setenv="NIX_DISK_IMAGE=$NIX_DISK_IMAGE" \
      --property="StandardOutput=file:$state_dir/run.log" \
      --property="StandardError=file:$state_dir/run.log" \
      "$state_dir/result/bin/run-$hostName-vm" "${qemu_args[@]}"
    pid=$(systemctl --user show -p MainPID --value rem-vm.service)
  else
    setsid "$state_dir/result/bin/run-$hostName-vm" "${qemu_args[@]}" >"$state_dir/run.log" 2>&1 </dev/null &
    pid=$!
  fi
  echo "$pid" >"$pid_file"

  for _ in $(seq 1 180); do
    if ! kill -0 "$pid" 2>/dev/null; then
      echo "rem-vm-start: VM exited before SSH became ready. Check $state_dir/run.log and $state_dir/serial.log." >&2
      exit 1
    fi
    if rem-vm-run true 2>/dev/null; then
      echo ">>> VM is ready (pid $pid, SSH on 127.0.0.1:$vmPort)."
      exit 0
    fi
    sleep 0.5
  done

  echo "rem-vm-start: timed out waiting for SSH. Check $state_dir/serial.log." >&2
  exit 1
else
  qemu_args+=(-device virtio-vga -display gtk)
  cleanup_window() {
    if [ -n "${pid:-}" ] && kill -0 "$pid" 2>/dev/null; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
    fi
    rm -f "$state_dir/disk.qcow2" "$state_dir/key" "$state_dir/key.pub" \
      "$state_dir/pid" "$state_dir/qmp.sock" "$state_dir/result"
  }
  trap cleanup_window EXIT INT TERM

  echo ">>> Opening VM window (SSH on 127.0.0.1:$vmPort)..."
  "$state_dir/result/bin/run-$hostName-vm" "${qemu_args[@]}" >"$state_dir/run.log" 2>&1 &
  pid=$!
  echo "$pid" >"$pid_file"
  wait "$pid"
fi
