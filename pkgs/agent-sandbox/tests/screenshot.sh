# agent-screenshotd takes screenshots on the host and sends them over its socket. It once saved
# them itself in the agent's ~/tmp, following symlinks the agent planted there at the coming
# screenshot names, so the agent could make the host overwrite the user's files.
set -euo pipefail
export HOME=$PWD/home
mkdir -p fakes "$HOME/tmp"
# grim writes the PNG to the file it is given, or to stdout for "-".
cat >fakes/grim <<'GRIM'
#!/bin/sh
for out; do :; done
if [ "$out" = - ]; then printf PNG; else printf PNG >"$out"; fi
GRIM
printf '#!/bin/sh\n' >fakes/notify-send
chmod +x fakes/*

sock=$PWD/screenshot.sock
PATH=$PWD/fakes:$PATH agent-screenshotd "$sock" &
daemon=$!
trap 'kill $daemon' EXIT
for _ in $(seq 50); do [ -S "$sock" ] && break; sleep 0.1; done

# The agent's trap: symlinks to a host file at the next ten seconds' names.
echo host >host-file
now=$(date +%s)
planted=()
for s in $(seq 0 9); do
  planted+=("captura-$(date -d "@$((now + s))" +%Y%m%d-%H%M%S).png")
  ln -s "$PWD/host-file" "$HOME/tmp/${planted[-1]}"
done

# One request, as `screenshot` sends it: the status line to stdout, the PNG to reply.png.
status=$(python3 - "$sock" <<'PY'
import socket
import sys
with socket.socket(socket.AF_UNIX) as s:
    s.connect(sys.argv[1])
    s.sendall(b"all")
    reply = s.makefile("rb")
    print(reply.readline().decode(errors="replace").strip())
    open("reply.png", "wb").write(reply.read())
PY
)

if [ "$(cat host-file)" != host ]; then
  echo "the host followed the agent's symlink and overwrote the file" >&2
  exit 1
fi
if [[ " ${planted[*]} " != *" ${status#ok } "* ]]; then
  echo "the screenshot ($status) missed the planted names: nothing was tested" >&2
  exit 1
fi
if [ "$(cat reply.png)" != PNG ]; then
  echo "the screenshot did not come back over the socket" >&2
  exit 1
fi
