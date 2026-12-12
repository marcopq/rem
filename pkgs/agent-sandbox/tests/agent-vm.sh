# agent-vmd and the sandbox rem-vm-* wrappers: ownership enforcement (.agent-owned), clean host
# environment, pre/post-launch failure handling, atomic screenshot delivery, key RPC, and shadowed
# rem-vm-open.
set -euo pipefail

export HOME="$PWD/home"
export XDG_CACHE_HOME="$PWD/cache"
export XDG_RUNTIME_DIR="$PWD/run"
mkdir -p "$HOME" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR/agent-vm" "$PWD/mock-bin"

state_dir="$XDG_CACHE_HOME/rem-vm"
sock="$XDG_RUNTIME_DIR/agent-vm/vm.sock"
env_dump="$PWD/start-env.txt"
shot_arg="$PWD/shot-arg.txt"
notify_log="$PWD/notify.txt"
stop_called="$PWD/stop-called.txt"
start_mode="$PWD/start-mode.txt"

cat >"$PWD/mock-bin/rem-vm-start" <<EOF
#!/bin/sh
set -eu
env >"$env_dump"
mode=""
if [ -f "$start_mode" ]; then mode=\$(cat "$start_mode"); fi
if [ "\$mode" = "fail-pre" ]; then
  echo "rem-vm: insufficient memory" >&2
  exit 1
fi
rm -rf "$state_dir"
mkdir -m 0700 "$state_dir"
echo "\$PPID" >"$state_dir/pid"
printf 'FAKE-ED25519-KEY\n' >"$state_dir/key"
chmod 0600 "$state_dir/key"
echo "serial boot line" >"$state_dir/serial.log"
if [ "\$mode" = "fail-post" ]; then
  echo "rem-vm-start: timed out waiting for SSH" >&2
  exit 1
fi
echo ">>> Mock VM started"
EOF

cat >"$PWD/mock-bin/rem-vm-stop" <<EOF
#!/bin/sh
set -eu
echo called >>"$stop_called"
rm -f "$state_dir/pid" "$state_dir/key" "$state_dir/.agent-owned"
echo ">>> Mock VM stopped"
EOF

cat >"$PWD/mock-bin/rem-vm-screenshot" <<EOF
#!/bin/sh
set -eu
echo "\$1" >"$shot_arg"
printf '\x89PNG\r\n\x1a\nMOCKPNG' >"\$1"
echo "\$1"
EOF

cat >"$PWD/mock-bin/notify-send" <<EOF
#!/bin/sh
printf '%s\n' "\$*" >>"$notify_log"
EOF

chmod +x "$PWD/mock-bin/"*

# Start agent-vmd with poisoned env vars to verify clean_env() strips them before running host
# rem-vm-* commands.
REM_REPO=/evil NH_FLAKE=/evil SHARED_DIR=/evil QEMU_NET_OPTS=evil \
  PATH="$PWD/mock-bin:$PATH" AGENT_VMD_VM_PORT=2299 \
  agent-vmd "$sock" &
vmd_pid=$!
trap 'kill "$vmd_pid" 2>/dev/null || true' EXIT

for _ in $(seq 1 50); do
  [ -S "$sock" ] && break
  sleep 0.05
done
if [ ! -S "$sock" ]; then
  echo "FAIL: agent-vmd did not create socket at $sock" >&2
  exit 1
fi

# 1. rem-vm-open must be shadowed inside the sandbox.
if rem-vm-open 2>/dev/null; then
  echo "FAIL: rem-vm-open succeeded inside sandbox" >&2
  exit 1
fi

# 2. A user-owned VM (live pid, no .agent-owned) must not be accessible or stoppable by the sandbox.
mkdir -p "$state_dir"
echo "$$" >"$state_dir/pid"
printf 'USER-SECRET-KEY\n' >"$state_dir/key"
echo "USER-PRIVATE-SERIAL" >"$state_dir/serial.log"
if rem-vm-start 2>/dev/null; then
  echo "FAIL: rem-vm-start ran while user VM was active" >&2
  exit 1
fi
if rem-vm-stop 2>/dev/null; then
  echo "FAIL: rem-vm-stop stopped a user-owned VM" >&2
  exit 1
fi
if rem-vm-screenshot "$PWD/user.png" 2>/dev/null; then
  echo "FAIL: rem-vm-screenshot captured a user-owned VM" >&2
  exit 1
fi
if rem-vm-run true 2>/dev/null; then
  echo "FAIL: rem-vm-run accessed a user-owned VM" >&2
  exit 1
fi
rm -f "$state_dir/pid" "$state_dir/key"

# 3. rem-vm-stop without .agent-owned and without a running VM must NOT call host rem-vm-stop.
stop_idle=$(rem-vm-stop)
if [[ "$stop_idle" != *"No VM is running"* ]] || [ -e "$stop_called" ]; then
  echo "FAIL: rem-vm-stop invoked host rem-vm-stop without .agent-owned" >&2
  exit 1
fi

# 4. Pre-launch rem-vm-start failure must NOT leak the previous user VM's serial.log.
echo fail-pre >"$start_mode"
pre_out=$(rem-vm-start 2>&1 || true)
if [[ "$pre_out" == *"USER-PRIVATE-SERIAL"* ]]; then
  echo "FAIL: pre-launch rem-vm-start failure leaked user serial.log" >&2
  exit 1
fi

# 5. Post-launch rem-vm-start failure must clean up the orphaned VM via host rem-vm-stop.
echo fail-post >"$start_mode"
post_out=$(rem-vm-start 2>&1 || true)
if [[ "$post_out" != *"serial boot line"* ]] || [ ! -s "$stop_called" ] || [ -e "$state_dir/pid" ]; then
  echo "FAIL: post-launch rem-vm-start failure did not stream logs and clean up orphaned VM" >&2
  exit 1
fi
rm -f "$start_mode" "$stop_called"

# 6. Normal rem-vm-start succeeds, strips poisoned env vars, marks .agent-owned, and notifies user.
out=$(rem-vm-start)
if [[ "$out" != *"Mock VM started"* ]]; then
  echo "FAIL: rem-vm-start did not stream log output: $out" >&2
  exit 1
fi
if [ ! -f "$state_dir/.agent-owned" ]; then
  echo "FAIL: agent-vmd did not create .agent-owned" >&2
  exit 1
fi
if grep -qE '^(REM_REPO|NH_FLAKE|SHARED_DIR|QEMU_NET_OPTS)=' "$env_dump"; then
  echo "FAIL: poisoned env vars leaked to host rem-vm-start" >&2
  exit 1
fi
if [ ! -s "$notify_log" ]; then
  echo "FAIL: agent-vmd did not send start notification" >&2
  exit 1
fi

# 7. Second rem-vm-start fails while VM is running.
if rem-vm-start 2>/dev/null; then
  echo "FAIL: second rem-vm-start succeeded" >&2
  exit 1
fi

# 8. rem-vm-screenshot rejects directory targets upfront and saves valid PNG atomically.
if rem-vm-screenshot "$PWD" 2>/dev/null; then
  echo "FAIL: rem-vm-screenshot accepted a directory target" >&2
  exit 1
fi
if [ -e "$shot_arg" ]; then
  echo "FAIL: rem-vm-screenshot called host daemon for invalid directory target" >&2
  exit 1
fi
shot=$(rem-vm-screenshot "$PWD/sandbox-shot.png")
if [ "$shot" != "$PWD/sandbox-shot.png" ] || [ ! -s "$shot" ]; then
  echo "FAIL: rem-vm-screenshot did not write PNG" >&2
  exit 1
fi
if [ "$(cat "$shot_arg")" = "$PWD/sandbox-shot.png" ]; then
  echo "FAIL: host rem-vm-screenshot wrote directly to sandbox path" >&2
  exit 1
fi

# 9. key RPC returns port + key, and rem-vm-run rejects unsafe REM_VM_USER before invoking ssh.
key_reply=$(python3 - "$sock" <<'PY'
import socket, sys
with socket.socket(socket.AF_UNIX) as s:
    s.connect(sys.argv[1])
    s.sendall(b"key\n")
    print(s.makefile("rb").read().decode("utf-8"), end="")
PY
)
if [[ "$key_reply" != $'ok 2299\nFAKE-ED25519-KEY' ]]; then
  echo "FAIL: unexpected key RPC reply: $key_reply" >&2
  exit 1
fi
if REM_VM_USER=-oProxyCommand=evil rem-vm-run true 2>/dev/null; then
  echo "FAIL: rem-vm-run accepted unsafe REM_VM_USER" >&2
  exit 1
fi

# 10. rem-vm-stop stops the agent-owned VM and cleans up.
stop_out=$(rem-vm-stop)
if [[ "$stop_out" != *"Mock VM stopped"* ]]; then
  echo "FAIL: rem-vm-stop did not stream output: $stop_out" >&2
  exit 1
fi
if [ -e "$state_dir/.agent-owned" ] || [ -e "$state_dir/pid" ]; then
  echo "FAIL: rem-vm-stop left state behind" >&2
  exit 1
fi
