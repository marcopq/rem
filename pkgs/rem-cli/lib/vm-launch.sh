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
  if [[ "$old_pid" =~ ^[1-9][0-9]*$ ]] && kill -0 "$old_pid" 2>/dev/null; then
    echo "rem-vm: a VM is already running (pid $old_pid). Use rem-vm-apply or rem-vm-stop." >&2
    exit 1
  fi
fi
if command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet rem-vm.service 2>/dev/null; then
  echo "rem-vm: rem-vm.service is already active. Use rem-vm-apply or rem-vm-stop." >&2
  exit 1
fi

if [ "$headless" = "0" ] && [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
  echo "rem-vm-open: no DISPLAY or WAYLAND_DISPLAY set. Use rem-vm-start for headless mode." >&2
  exit 1
fi

min_mem="${REM_VM_MIN_MEM:-$vmMinMemMiB}"
mem_avail_kb=0
while read -r key val _; do
  if [ "$key" = "MemAvailable:" ]; then
    mem_avail_kb=$val
    break
  fi
done </proc/meminfo
mem_avail_mib=$((mem_avail_kb / 1024))
if [ "$mem_avail_mib" -lt "$min_mem" ]; then
  echo "rem-vm: need at least ${min_mem} MiB of available memory (have ${mem_avail_mib} MiB; set REM_VM_MIN_MEM to override)." >&2
  exit 1
fi

if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
  echo ">>> Warning: /dev/kvm is not accessible; QEMU will fall back to slow software emulation." >&2
fi

# Build before wiping $state_dir so a failed build keeps previous logs and screenshots intact.
echo ">>> Building VM for $hostName..."
vm_out=$(nix build "${override[@]}" --no-link --print-out-paths \
  ".#nixosConfigurations.$hostName.config.system.build.vm")

rm -rf "$state_dir"
mkdir -p "$(dirname "$state_dir")"
mkdir -m 0700 "$state_dir"
ln -s "$vm_out" "$state_dir/result"
ssh-keygen -q -t ed25519 -N "" -f "$state_dir/key"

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
      --property="StandardError=inherit" \
      "$state_dir/result/bin/run-$hostName-vm" "${qemu_args[@]}"
    pid=0
    for _ in $(seq 1 20); do
      pid=$(systemctl --user show -p MainPID --value rem-vm.service 2>/dev/null || echo 0)
      if [[ "$pid" =~ ^[1-9][0-9]*$ ]]; then
        break
      fi
      if ! systemctl --user is-active --quiet rem-vm.service 2>/dev/null; then
        break
      fi
      sleep 0.1
    done
    if [[ ! "$pid" =~ ^[1-9][0-9]*$ ]]; then
      echo "rem-vm-start: rem-vm.service failed to start. Check $state_dir/run.log and journalctl --user -u rem-vm.service." >&2
      exit 1
    fi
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
    if REM_VM_USER=root rem-vm-run true 2>/dev/null; then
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
    if [[ "${pid:-}" =~ ^[1-9][0-9]*$ ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM -- -"$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
      for _ in $(seq 1 10); do
        if ! kill -0 "$pid" 2>/dev/null; then
          break
        fi
        sleep 0.5
      done
      if kill -0 "$pid" 2>/dev/null; then
        kill -KILL -- -"$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
      fi
    fi
    rm -f "$state_dir/disk.qcow2" "$state_dir/key" "$state_dir/key.pub" \
      "$state_dir/pid" "$state_dir/qmp.sock" "$state_dir/result" "$state_dir/result-toplevel"
  }
  trap cleanup_window EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM

  echo ">>> Opening VM window (SSH on 127.0.0.1:$vmPort)..."
  setsid "$state_dir/result/bin/run-$hostName-vm" "${qemu_args[@]}" >"$state_dir/run.log" 2>&1 &
  pid=$!
  echo "$pid" >"$pid_file"
  rc=0
  wait "$pid" || rc=$?
  if [ "$rc" -ne 0 ]; then
    echo "rem-vm-open: VM exited with status $rc. Check $state_dir/run.log and $state_dir/serial.log." >&2
    exit "$rc"
  fi
fi
