# Activation helpers shared by the home/ modules, given to each as the `remLib` argument: each
# function returns a bash snippet for a `home.activation` entry.
{ lib, pkgs, ... }:

let
  jq = lib.getExe pkgs.jq;
  # Grouped: callers combine it with `||`.
  isStoreLink = dest: ''{ [ -L ${dest} ] && [[ "$(readlink ${dest})" == /nix/store/* ]]; }'';

  # Copies `source` to `target` (an absolute path) once: when it is missing, or still a link into
  # the store left by an older generation that managed the file. After that the file belongs to
  # the user and the apps that rewrite it. `onSeed` runs (as bash) right after a copy.
  seedFile =
    {
      target,
      source,
      mode ? "644",
      onSeed ? "",
    }:
    let
      dest = lib.escapeShellArg target;
    in
    ''
      if [ ! -e ${dest} ] || ${isStoreLink dest}; then
        run mkdir -p "$(dirname ${dest})"
        run rm -f ${dest}
        run install -m${mode} ${lib.escapeShellArg source} ${dest}
        ${onSeed}
      fi
    '';

  # Merges the JSON object in `source` into `target` (an absolute path) with jq's `*`: objects
  # merge key by key, everything else in `source` wins; keys only in `target` stay. For files an
  # app also writes. A missing or empty target counts as {}; an invalid one, or one whose result
  # would not be an object, is left as is with a warning. The file is only replaced (atomically)
  # when the merge changes its content.
  mergeJsonFile =
    {
      target,
      source,
      mode ? "644",
    }:
    let
      dest = lib.escapeShellArg target;
    in
    ''
      if [ -z "''${DRY_RUN:-}" ]; then
        (
        dest=${dest}
        mkdir -p "$(dirname "$dest")"
        if ${isStoreLink ''"$dest"''}; then rm -f "$dest"; fi
        current="$dest"
        [ -s "$dest" ] || current=/dev/null
        tmp=$(mktemp "$(dirname "$dest")/.$(basename "$dest").XXXXXX")
        if ! ${jq} -n --slurpfile cur "$current" --slurpfile new ${lib.escapeShellArg source} \
          '($cur[0] // {}) * $new[0] | if type == "object" then . else error("not an object") end' \
          >"$tmp"; then
          rm -f "$tmp"
          echo "mergeJsonFile: $dest is not valid JSON or not an object, left as is" >&2
        elif [ "$current" != /dev/null ] &&
          ${jq} -n -e --slurpfile a "$dest" --slurpfile b "$tmp" '$a[0] == $b[0]' >/dev/null; then
          rm -f "$tmp"
        else
          chmod ${mode} "$tmp"
          mv -f "$tmp" "$dest"
        fi
        )
      fi
    '';
in
{
  _module.args.remLib = { inherit seedFile mergeJsonFile; };
}
