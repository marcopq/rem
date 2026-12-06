#!@bash@/bin/bash
# Omarchy's login screen as greetd runs it for the `greeter` user: Hyprland with
# default/splash/greeter.lua, which runs the Quickshell greeter (ui/greeter.qml) and exits with
# it. Replaces upstream's default/splash/greeter, which reads /etc/vconsole.conf and /usr/share.
# Ported from nixarchy (github olafkfreund/nixarchy, MIT), its nixarchy-greetd launcher.
set -euo pipefail

if [ "$#" -ne 5 ]; then
  echo "usage: omarchy-greetd <user> <session> <palette-path> <xkb-layout> <xkb-variant>" >&2
  exit 2
fi

user=$1
session=$2
palette=$3
layout=$4
variant=$5

if [ -z "$user" ]; then
  echo "omarchy-greetd: login user must not be empty" >&2
  exit 2
fi

case "$session" in
  /*) ;;
  *)
    echo "omarchy-greetd: session launcher must be an absolute path: $session" >&2
    exit 2
    ;;
esac

: "${XDG_RUNTIME_DIR:?XDG_RUNTIME_DIR must be set}"

# Read by greeter.qml: the user to log in, the session greetd starts, the colours file (empty:
# upstream's defaults) and the keyboard layouts for greeter.lua and the layout button.
export OMARCHY_GREETER_USER=$user
export OMARCHY_GREETER_SESSION=$session
export OMARCHY_GREETER_COLORS=$palette
export OMARCHY_SPLASH_XKBLAYOUT=${layout:-us}
export OMARCHY_SPLASH_XKBVARIANT=$variant

# The greeter user has no home of its own to keep caches and state in.
export XDG_CACHE_HOME="$XDG_RUNTIME_DIR/cache"
export XDG_CONFIG_HOME="$XDG_RUNTIME_DIR/config"
export XDG_STATE_HOME="$XDG_RUNTIME_DIR/state"
export XDG_DATA_HOME="$XDG_RUNTIME_DIR/data"
mkdir -p "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$XDG_STATE_HOME" "$XDG_DATA_HOME"

# greeter.lua runs `quickshell` and `hyprctl` by name.
export PATH="@hyprland@/bin:@quickshell@/bin:@coreutils@/bin${PATH:+:$PATH}"

exec @hyprland@/bin/Hyprland --config "@greeterLua@"
