# Screenshots: agent-screenshotd takes them on the host, screenshot saves them in the sandbox.
set -euo pipefail
export HOME=$PWD/home XDG_RUNTIME_DIR=$PWD/run
mkdir -p fakes "$HOME/tmp" "$XDG_RUNTIME_DIR"
# grim writes the PNG to the file it is given, or to stdout for "-".
cat >fakes/grim <<'GRIM'
#!/bin/sh
for out; do :; done
if [ "$out" = - ]; then printf PNG; else printf PNG >"$out"; fi
GRIM
printf '#!/bin/sh\n' >fakes/notify-send
chmod +x fakes/*

PATH=$PWD/fakes:$PATH agent-screenshotd "$XDG_RUNTIME_DIR/screenshot.sock" &
daemon=$!
trap 'kill $daemon' EXIT
for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/screenshot.sock" ] && break; sleep 0.1; done

# The agent plants symlinks at the next few seconds' screenshot names, pointing to a host file.
# When the host saved screenshots in the agent's ~/tmp, it followed them and overwrote the file.
echo host >host-file
now=$(date +%s)
for s in $(seq 0 9); do
  ln -s "$PWD/host-file" "$HOME/tmp/captura-$(date -d "@$((now + s))" +%Y%m%d-%H%M%S).png"
done
saved=$(screenshot)
file=$HOME/tmp/${saved#\~/tmp/}

[ "$(cat host-file)" = host ] || { echo "a screenshot overwrote the host file" >&2; exit 1; }
if [ -L "$file" ] || [ "$(cat "$file")" != PNG ]; then
  echo "screenshot not saved in $file" >&2
  exit 1
fi
