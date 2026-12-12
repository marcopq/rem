# Resolves and validates $hostRepo and $hostRem on the host (shared by agent-sandbox and
# rem-apply-ui). Canonicalizes with `realpath -m` to catch `.`, `..`, duplicate slashes, and
# symlinks pointing into the sandbox home.
_hr_home=$(realpath -m -- "$HOME")
_hr_sbx=$(realpath -m -- "$_hr_home/.local/share/agent-sandbox")
_hr_cache=$(realpath -m -- "$_hr_home/.cache")

_hr_prefix_or_eq() { [ "$1" = "$2" ] || [[ "$2" == "$1"/* ]]; }

_hr_resolve() {
  local p=$1
  case "$p" in
    /*) ;;
    \~/*) p=$_hr_home/${p#\~/} ;;
    *) p=$_hr_home/$p ;;
  esac
  p=$(realpath -m -- "$p")
  if [ -z "$p" ] || [ "$p" = "/" ] ||
    _hr_prefix_or_eq "$p" "$_hr_home" ||
    _hr_prefix_or_eq "$p" "$_hr_sbx" ||
    _hr_prefix_or_eq "$_hr_sbx" "$p" ||
    _hr_prefix_or_eq "$_hr_cache" "$p"; then
    echo "agent-sandbox: refusing unsafe host repo path: $1 ($p)" >&2
    exit 1
  fi
  printf '%s\n' "$p"
}

host_repo=$(_hr_resolve "$hostRepo")
host_rem=$(_hr_resolve "$hostRem")
