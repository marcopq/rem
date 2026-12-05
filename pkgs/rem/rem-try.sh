# rem-try: run a program from nixpkgs (the system's pinned version) without installing it.
# Usage: rem-try <package> [args...]
if [ $# -eq 0 ]; then
  echo "Usage: rem-try <package> [args...]" >&2
  echo "Runs the program of nixpkgs#<package> without installing it." >&2
  exit 2
fi
package=$1
shift
exec nix run "nixpkgs#$package" -- "$@"
