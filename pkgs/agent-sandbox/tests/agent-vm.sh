# agent-vmd and the sandbox rem-vm-* wrappers: ownership enforcement (.agent-owned), clean host
# environment, atomic screenshot delivery, and shadowed rem-vm-open.
set -euo pipefail

export HOME="$PWD/home"
export XDG_CACHE_HOME="$PWD/cache"
export XDG_RUNTIME_DIR="$PWD/run"
mkdir -p "$HOME" "$XDG_CACHE_HOME" "$XDG_RUNTIME_DIR" "$PWD/mock-bin"

state_dir="$XDG_CACHE_HOME/rem-vm"
env_dump="$PWD/start-env.txt"
shot_arg="$PWD/shot-arg.txt"
notify_log="$PWD/notify.txt"

cat >"$PWD/mock-bin/rem-vm-start" <<EOF
#!/bin/sh
set -eu
env >"$env_dump"
mkdir -p "$state_dir"
echo "\$PPID" >"$state_dir/pid"
printf 'FAKE-ED25519-KEY\n' >"$state_dir/key"
chmod 0600 "$state_dir/key"
echo ">>> Mock VM started"
EOF

cat >"$PWD/mock-bin/rem-vm-stop" <<EOF
#!/bin/sh
set -eu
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
  agent-vmd "$XDG_RUNTIME_DIR/vm.sock" &
vmd_pid=$!
trap 'kill "$vmd_pid" 2>/dev/null || true' EXIT

for _ in $(seq 1 50); do
  [ -S "$XDG_RUNTIME_DIR/vm.sock" ] && break
  sleep 0.05
done

# 1. rem-vm-open must be shadowed inside the sandbox.
if rem-vm-open 2>/dev/null; then
  echo "FAIL: rem-vm-open succeeded inside sandbox" >&2
  exit 1
fi

# 2. A user-owned VM (live pid, no .agent-owned) must not be accessible or stoppable by the sandbox.
mkdir -p "$state_dir"
echo "$$" >"$state_dir/pid"
printf 'USER-SECRET-KEY\n' >"$state_dir/key"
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

# 3. rem-vm-start succeeds, strips poisoned env vars, marks .agent-owned, and notifies the user.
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

# 4. Second rem-vm-start fails while VM is running.
if rem-vm-start 2>/dev/null; then
  echo "FAIL: second rem-vm-start succeeded" >&2
  exit 1
fi

# 5. rem-vm-screenshot saves PNG inside sandbox without passing sandbox path to host.
shot=$(rem-vm-screenshot "$PWD/sandbox-shot.png")
if [ "$shot" != "$PWD/sandbox-shot.png" ] || [ ! -s "$shot" ]; then
  echo "FAIL: rem-vm-screenshot did not write PNG" >&2
  exit 1
fi
if [ "$(cat "$shot_arg")" = "$PWD/sandbox-shot.png" ]; then
  echo "FAIL: host rem-vm-screenshot wrote directly to sandbox path" >&2
  exit 1
fi

# 6. rem-vm-run rejects unsafe REM_VM_USER before invoking ssh.
if REM_VM_USER=-oProxyCommand=evil rem-vm-run true 2>/dev/null; then
  echo "FAIL: rem-vm-run accepted unsafe REM_VM_USER" >&2
  exit 1
fi

# 7. rem-vm-stop stops the agent-owned VM and cleans up.
stop_out=$(rem-vm-stop)
if [[ "$stop_out" != *"Mock VM stopped"* ]]; then
  echo "FAIL: rem-vm-stop did not stream output: $stop_out" >&2
  exit 1
fi
if [ -e "$state_dir/.agent-owned" ] || [ -e "$state_dir/pid" ]; then
  echo "FAIL: rem-vm-stop left state behind" >&2
  exit 1
fi
