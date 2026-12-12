# lib/repo-path.sh: resolving $defaultRepo when NH_FLAKE is unset (relative, nested, ~/, absolute).
# An unquoted ~/* pattern in bash case once expanded ~ to $HOME and broke ~/… paths.
set -euo pipefail
: "${repoPathLib:?}"

check() {
  local defaultRepo=$1 nh_flake=$2 expected=$3
  local got
  got=$(
    HOME=/home/alice
    if [ -n "$nh_flake" ]; then export NH_FLAKE=$nh_flake; else unset NH_FLAKE; fi
    # shellcheck disable=SC1090
    source "$repoPathLib"
    printf '%s' "$repo"
  )
  if [ "$got" != "$expected" ]; then
    echo "defaultRepo='$defaultRepo' NH_FLAKE='$nh_flake': got '$got', expected '$expected'" >&2
    exit 1
  fi
}

check "nixos-config" "" "/home/alice/nixos-config"
check "repos/nixos-config" "" "/home/alice/repos/nixos-config"
check "repos/nixos-config/" "" "/home/alice/repos/nixos-config"
check "repos/nixos-config///" "" "/home/alice/repos/nixos-config"
check "~/repos/nixos-config" "" "/home/alice/repos/nixos-config"
check "~/repos/nixos-config/" "" "/home/alice/repos/nixos-config"
check "/srv/nixos-config/" "" "/srv/nixos-config"
check "repos/nixos-config" "/override/repo" "/override/repo"

# Empty NH_FLAKE falls back to defaultRepo (same as unset).
got=$(
  HOME=/home/alice
  export NH_FLAKE=""
  defaultRepo="repos/nixos-config"
  # shellcheck disable=SC1090
  source "$repoPathLib"
  printf '%s' "$repo"
)
if [ "$got" != "/home/alice/repos/nixos-config" ]; then
  echo "empty NH_FLAKE: got '$got', expected '/home/alice/repos/nixos-config'" >&2
  exit 1
fi
