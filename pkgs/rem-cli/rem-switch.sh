# rem-switch: apply the user's repo: the system (root: Omarchy's password prompt), then the home
# config.
# Usage: rem-switch
# rem-switch-home applies only the home config. Builds the rem the user's flake.lock pins, or
# $REM_REPO's checkout (lib/repos.sh). Set by default.nix: $hostName, $user.
if [ $# != 0 ]; then
  echo "Usage: rem-switch (rem-switch-home applies only the home config)" >&2
  exit 2
fi
echo ">>> nh os switch" && nh os switch -H "$hostName" "${override[@]}"
echo ">>> nh home switch" && nh home switch -c "$user@$hostName" "${override[@]}"
