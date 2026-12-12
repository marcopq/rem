# rem-update: update the user's repo to the latest published rem (and its other inputs), show what
# rem changed in the defaults of the desktop files the user keeps own copies of, build, apply and
# commit flake.lock.
# Usage: rem-update
# Applies with rem-switch-boot: the new system runs from the next boot (it asks for the password),
# the home config now. If the build fails, or it stops before the system is set for the next boot
# (password cancelled, Ctrl-C, the window closed), flake.lock is put back. Never changes the user's
# copies (user/config/). The repo is $NH_FLAKE, default ~/nixos-config. Set by default.nix:
# $hostName, $user.
if [ $# != 0 ]; then
  echo "Usage: rem-update" >&2
  exit 2
fi
cd "${NH_FLAKE:-$HOME/nixos-config}"
export NH_FLAKE=$PWD
if ! git diff --quiet HEAD -- flake.lock; then
  echo "rem-update: flake.lock has uncommitted changes; commit or drop them first." >&2
  exit 1
fi

# Another machine may have published a newer flake.lock: updating here too would make the two
# conflict (rem#13).
if upstream=$(git rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null); then
  git fetch --quiet || { echo "rem-update: could not fetch $upstream." >&2 && exit 1; }
  behind=$(git rev-list --count "HEAD..$upstream")
  if [ "$behind" != 0 ]; then
    echo "rem-update: $upstream has $behind commit(s) this repo lacks (another machine?);" \
      "run 'git pull' in $PWD first." >&2
    exit 1
  fi
fi

rem_path() {
  nix eval --raw --impure --expr "(builtins.getFlake \"git+file://$PWD\").inputs.rem.outPath"
}

# From here on, a failure or interruption puts flake.lock back, unless the new system is already set
# for the next boot: then the lock that built it is kept and committed.
saved=$(mktemp)
cp flake.lock "$saved"
# The system the machine boots next: rem-switch-boot changes it, the running one stays until then.
profile=/nix/var/nix/profiles/system
system=$(readlink -f "$profile")
applied=0
commit() {
  local rev
  git diff --quiet HEAD -- flake.lock && return 0
  rev=$(jq -r '.nodes.rem.locked.rev // "" | .[:7]' flake.lock)
  git commit --quiet -m "Update rem${rev:+ to $rev}" -- flake.lock
  echo ">>> Committed flake.lock${rev:+ (rem $rev)}."
}
restore() {
  if [ "$applied" = 0 ]; then
    if [ "$(readlink -f "$profile")" != "$system" ]; then
      commit
      # nh sets the profile before the boot entry: rem-switch-boot redoes both and the home config.
      echo "rem-update: the update stopped after the system was registered; run rem-switch-boot" \
        "to finish it (the boot entry and the home config)." >&2
    elif ! cmp -s "$saved" flake.lock; then
      cp --remove-destination "$saved" flake.lock &&
        echo "rem-update: flake.lock put back as it was" >&2
    fi
  fi
  rm -f "$saved"
}
trap restore EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

old=$(rem_path)
echo ">>> nix flake update" && nix flake update
new=$(rem_path)

if cmp -s "$saved" flake.lock; then
  # Nothing new; still apply what does not run this repo yet (a pulled lock, an earlier run whose
  # home config failed).
  toplevel=$(nix eval --raw ".#nixosConfigurations.$hostName.config.system.build.toplevel.outPath")
  if [ "$toplevel" = "$system" ]; then
    applied=1
    home=$(nix eval --raw ".#homeConfigurations.\"$user@$hostName\".activationPackage.outPath")
    state=${XDG_STATE_HOME:-$HOME/.local/state}
    if [ "$home" = "$(readlink -f "$state/home-manager/gcroots/current-home" || true)" ]; then
      echo ">>> Already up to date."
    else
      echo ">>> Nothing new, but the home config does not run this repo yet: applying it."
      REM_REPO="" rem-switch-home
    fi
    if [ "$system" != "$(readlink -f /run/current-system)" ]; then
      echo ">>> Reboot to run the new system."
    fi
    exit 0
  fi
  echo ">>> Nothing new, but the system is not set to this repo yet: applying it."
fi

if [ "$old" != "$new" ] && [ -d user/config ]; then
  changed=0
  while IFS= read -r -d '' copy; do
    rel=${copy#user/config/}
    a=$old/home/config/$rel
    b=$new/home/config/$rel
    [ -e "$a" ] || [ -e "$b" ] || continue
    [ -e "$a" ] || a=/dev/null
    [ -e "$b" ] || b=/dev/null
    cmp -s "$a" "$b" && continue
    echo ">>> rem changed its default for ~/.config/$rel (you keep your own copy, $copy):"
    diff -u --label "rem, before" --label "rem, now" "$a" "$b" || [ $? = 1 ]
    changed=1
  done < <(find user/config -type f -print0 | sort -z)
  if [ "$changed" = 1 ]; then
    echo ">>> Your copies were not changed: take what you want into them (or make the change on"
    echo ">>> the desktop, then rem-config-sync)."
  fi
fi

# The published rem it is about to commit, never a checkout named in the environment. Built first,
# so a failing build stops before the password prompt.
REM_REPO="" rem-build
REM_REPO="" rem-switch-boot
applied=1
commit
