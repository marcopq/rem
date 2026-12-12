# Resolves the user's NixOS config repo ($NH_FLAKE, or $defaultRepo relative to $HOME).
case "$defaultRepo" in
  /*) default_repo=$defaultRepo ;;
  \~/*) default_repo=$HOME/${defaultRepo#\~/} ;;
  *) default_repo=$HOME/$defaultRepo ;;
esac
while [ "$default_repo" != "/" ] && [ "${default_repo%/}" != "$default_repo" ]; do
  default_repo=${default_repo%/}
done
repo=${NH_FLAKE:-$default_repo}
