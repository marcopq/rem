# agent-sandbox: run a command inside the coding agents' bubblewrap sandbox.
# Usage: agent-sandbox --config <file> <command> [args...] | agent-sandbox --build <command> [args...]
# --config: the sandbox home/agent-sandbox.nix describes in <file> (JSON: label, PATH, mounts,
#   D-Bus calls, hyprctl queries, files for agent-sandbox-seed).
# --build: minimal sandbox used by rem-apply on the host: no D-Bus, display or GPU, an empty
#   $HOME (plus a build cache), the user's repo and the agent's clone read-only.
# Set by default.nix: $hostRepoInside, $agentRepoInBuild, $applyUnitPath, $hyprctlReadonly,
# $screenshotd.

U=$HOME
R=${XDG_RUNTIME_DIR:?}
SBX_HOME=$U/.local/share/agent-sandbox/home

args=(
  --unshare-all --share-net --die-with-parent
  --proc /proc --dev /dev
  --ro-bind /nix/store /nix/store
  --ro-bind /nix/var/nix/daemon-socket /nix/var/nix/daemon-socket
  --ro-bind /nix/var/nix/profiles /nix/var/nix/profiles
  --symlink /nix/var/nix/profiles/system /run/current-system
  --ro-bind /etc /etc
  --ro-bind /bin /bin --ro-bind /usr /usr --ro-bind /lib64 /lib64
  --clearenv
  --setenv HOME "$U" --setenv USER "$USER" --setenv LOGNAME "$USER"
  --setenv NIX_REMOTE daemon
  --setenv LANG "${LANG:-C.UTF-8}"
)

case "${1:-}" in
--build)
  shift
  mkdir -p "$U/.cache/rem-apply"
  args+=(
    --new-session
    --tmpfs /tmp
    --tmpfs "$U"
    --bind "$U/.cache/rem-apply" "$U/.cache"
    --ro-bind "$U/nixos-config" "$U/nixos-config"
    --ro-bind-try "$SBX_HOME/nixos-config" "$agentRepoInBuild"
    --setenv PATH "$(dirname "$(command -v git)"):/run/current-system/sw/bin"
    --chdir /
  )
  exec bwrap "${args[@]}" "$@" {wl_keep}>&-
  ;;
--config)
  config=${2:?agent-sandbox: --config needs a file}
  shift 2
  ;;
*)
  echo "Usage: agent-sandbox --config <file> <command> [args...] | agent-sandbox --build <command> [args...]" >&2
  exit 1
  ;;
esac

# A list from the config, one item per line. ~ at the start of a path is the user's home.
list() { jq -r "$1 // [] | .[]" "$config" | sed "s|^~|$U|"; }

# Home Manager's packages (claude, mcp-nixos, ...) are in the real $HOME's profile, hidden
# inside: use the current generation's store path instead.
hm_path=$(readlink -f "$U/.local/state/home-manager/gcroots/current-home")/home-path

mkdir -p "$SBX_HOME" "$R/agent-sandbox/tmp"
bus="$R/agent-sandbox/bus-$$"

# Filtered session bus, one method at a time. No --talk: talking to a name opens every object of
# the process that owns it (e.g. the shell's own interfaces). Starting rem-apply and reading its
# job are always allowed; the rest comes from the config.
dbus_args=(
  --call="org.freedesktop.systemd1=org.freedesktop.systemd1.Unit.Start@$applyUnitPath"
  --call='org.freedesktop.systemd1=org.freedesktop.DBus.Properties.Get@/org/freedesktop/systemd1/job/*'
)
while IFS= read -r rule; do dbus_args+=(--call="$rule"); done < <(list .dbus.calls)
xdg-dbus-proxy "${DBUS_SESSION_BUS_ADDRESS:-unix:path=$R/bus}" "$bus" --filter "${dbus_args[@]}" &
proxy_pid=$!

# hyprctl through hyprctl-readonly (only the config's queries), when running under Hyprland.
sig=${HYPRLAND_INSTANCE_SIGNATURE:-}
hypr="$R/agent-sandbox/hypr-$$"
hypr_pid=
if [ -n "$sig" ] && [ -S "$R/hypr/$sig/.socket.sock" ]; then
  mapfile -t queries < <(list .hyprctl.queries)
  "$hyprctlReadonly" "$R/hypr/$sig/.socket.sock" "$hypr" "${queries[@]}" &
  hypr_pid=$!
fi
# ~/tmp inside: what the host leaves for the agent (screenshots). Files older than a day go, so a
# second sandbox started meanwhile doesn't delete the first one's.
mkdir -p "$SBX_HOME/tmp"
find "$SBX_HOME/tmp" -mindepth 1 -mtime +0 -delete
shot="$R/agent-sandbox/screenshot-$$"
"$screenshotd" "$shot" "$SBX_HOME/tmp" &
shot_pid=$!

wl="$R/agent-sandbox/wayland-$$"
trap 'kill $proxy_pid $hypr_pid $shot_pid 2>/dev/null; rm -f "$bus" "$wl" "$hypr" "$shot"' EXIT
for _ in $(seq 50); do
  [ -S "$bus" ] && [ -S "$shot" ] && { [ -z "$hypr_pid" ] || [ -S "$hypr" ]; } && break
  sleep 0.1
done

# Wayland: a socket Hyprland marks as a sandbox's (wl-security-context). Its clients get windows,
# input while focused, the clipboard and the GPU (dmabuf), but none of the privileged protocols
# Hyprland offers other clients (virtual keyboard and pointer, screen capture, other windows),
# which would let the agent type into the user's windows or read the screen. Hyprland serves it
# until the pipe below hangs up: its write end is held by this script only (not passed to bwrap),
# so it closes when the script ends, however it ends.
exec {wl_keep}<> <(:)
exec {wl_close}<"/proc/self/fd/$wl_keep"
wl_args=()
if [ -n "${WAYLAND_DISPLAY:-}" ] && "$wlSecurityContext" "$wl" "$wl_close" agent-sandbox; then
  wl_args=(--ro-bind "$wl" "$R/wayland-0" --setenv WAYLAND_DISPLAY wayland-0)
else
  echo "agent-sandbox: no Wayland inside the sandbox" >&2
fi
exec {wl_close}<&-

args+=(
  # /tmp shared by every running copy of the sandbox (in the host's runtime dir, emptied at
  # logout): a second copy of an app finds the first one's socket there, e.g. Antigravity
  # Desktop's single-instance socket, which also receives antigravity:// login links.
  --bind "$R/agent-sandbox/tmp" /tmp
  --ro-bind /sys /sys
  --ro-bind-try /run/opengl-driver /run/opengl-driver
  --ro-bind-try /run/opengl-driver-32 /run/opengl-driver-32
  --ro-bind /var/log/journal /var/log/journal
  --dev-bind /dev/dri /dev/dri
)
for d in /dev/nvidia*; do args+=(--dev-bind "$d" "$d"); done
args+=(
  # Home: private dir with the agent's clone and the user's repo as its origin (ro). The user
  # reaches this home from the host at $SBX_HOME.
  --bind "$SBX_HOME" "$U"
  --ro-bind "$U/nixos-config" "$hostRepoInside"
)
# The config's mounts, in order: read-only, writable, then hidden (an empty dir over it).
# An entry is a path (mounted at the same place) or {from, to}.
while IFS=$'\t' read -r from to; do
  args+=(--ro-bind "$from" "$to")
done < <(jq -r '.mounts.readOnly // [] | .[] | if type == "string" then [., .] else [.from, (.to // .from)] end | @tsv' "$config" | sed "s|^~|$U|; s|\t~|\t$U|")
while IFS=$'\t' read -r from to; do
  args+=(--bind "$from" "$to")
done < <(jq -r '.mounts.readWrite // [] | .[] | if type == "string" then [., .] else [.from, (.to // .from)] end | @tsv' "$config" | sed "s|^~|$U|; s|\t~|\t$U|")
while IFS= read -r d; do
  if [ -d "$d" ]; then args+=(--tmpfs "$d"); fi
done < <(list .mounts.hide)

args+=(
  # Runtime dir: only the sandbox's Wayland, the filtered session bus and hyprctl, the screenshot
  # socket, and PipeWire.
  --tmpfs "$R" --chmod 0700 "$R"
  "${wl_args[@]}"
  --ro-bind-try "$R/pipewire-0" "$R/pipewire-0"
  --ro-bind-try "$R/pulse" "$R/pulse"
  --ro-bind "$bus" "$R/bus"
  --ro-bind "$shot" "$R/screenshot.sock"
)
if [ -n "$hypr_pid" ]; then
  args+=(
    --ro-bind "$hypr" "$R/hypr/$sig/.socket.sock"
    --setenv HYPRLAND_INSTANCE_SIGNATURE "$sig"
  )
fi
path=$(list .path | paste -sd:)
args+=(
  --setenv PATH "${path:+$path:}$hm_path/bin:/run/current-system/sw/bin"
  --setenv AGENT_SANDBOX_CONFIG "$config"
  --setenv XDG_RUNTIME_DIR "$R"
  --setenv XDG_SESSION_TYPE wayland --setenv QT_QPA_PLATFORM wayland
  --setenv DBUS_SESSION_BUS_ADDRESS "unix:path=$R/bus"
  --setenv NIXOS_XDG_OPEN_USE_PORTAL 1
  --setenv NIX_PATH "${NIX_PATH:-nixpkgs=flake:nixpkgs}"
  --setenv NH_FLAKE "$U/nixos-config"
  --setenv T3CODE_ENVIRONMENT_LABEL "$(jq -r .label "$config")"
  --setenv TERM "${TERM:-xterm-256color}"
  --chdir "$U"
)
bwrap "${args[@]}" "$@" {wl_keep}>&-
