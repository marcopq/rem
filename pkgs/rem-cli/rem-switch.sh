# rem-switch: apply the user's repo: the system (root: Omarchy's password prompt), then the home
# config; with `home`, only the home config (no password).
# Usage: rem-switch [home]
# With the rem checkout when it has unpublished changes (lib/repos.sh). Set by default.nix:
# $hostName, $user.
case "$#:${1:-}" in
  0:) echo ">>> nh os switch" && nh os switch -H "$hostName" "${override[@]}" ;;
  1:home) ;;
  *) echo "Usage: rem-switch [home]" >&2 && exit 2 ;;
esac
echo ">>> nh home switch" && nh home switch -c "$user@$hostName" "${override[@]}"
