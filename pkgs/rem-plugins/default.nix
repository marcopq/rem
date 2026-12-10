# rem's Omarchy shell plugins. `plugin src` checks a plugin folder the way `omarchy plugin
# validate` does, plus that it never calls pacman or yay (neither exists here), and gives a
# derivation with `$out/plugin` (a link to the source) and the manifest's id as its `id`
# attribute, read at eval time. The home rem-shell module links each one into
# ~/.config/omarchy/plugins/<id>. A plugin with tests/<id>.test.js has it run with node, the
# plugin's folder in PLUGIN.
#
# Only Omarchy's light source is used, so home/ never evaluates Qt, Quickshell or Hyprland.
# An external plugin is a flake input with `flake = false`, passed as `plugin inputs.<name>`.
{
  lib,
  runCommand,
  omarchySrc,
  bash,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  jq,
  nodejs-slim,
}:

let
  plugin =
    src:
    let
      id = (lib.importJSON "${src}/manifest.json").id;
      tests = ./tests + "/${id}.test.js";
    in
    runCommand "rem-plugin-${id}"
      {
        inherit src;
        passthru = { inherit id; };
        nativeBuildInputs = [
          bash
          coreutils
          findutils
          gnugrep
          gnused
          jq
        ]
        ++ lib.optional (builtins.pathExists tests) nodejs-slim;
      }
      ''
        export OMARCHY_PATH=${omarchySrc}
        bash ${omarchySrc}/bin/omarchy-plugin-validate "$src"

        # Code lines (whole-line comments aside) that run pacman or yay.
        hits=$(
          find "$src" -type f \( -name '*.qml' -o -name '*.js' -o -name '*.sh' -o -name '*.bash' \) -print0 |
            xargs -0 -r grep -nHE '\b(pacman|yay)\b' |
            grep -vE ':[0-9]+:[[:space:]]*(//|#)' || true
        )
        if [ -n "$hits" ]; then
          echo "$src runs pacman or yay, which NixOS doesn't have:" >&2
          printf '%s\n' "$hits" >&2
          exit 1
        fi

        ${lib.optionalString (builtins.pathExists tests) ''
          PLUGIN="$src" node ${tests}
        ''}
        mkdir -p $out
        ln -s "$src" $out/plugin
      '';
in
{
  inherit plugin;

  # rem's own plugins, each its own derivation, named by its manifest id.
  plugins = lib.mapAttrs (
    name: drv:
    if drv.id == name then
      drv
    else
      throw "pkgs/rem-plugins: plugin `${name}` has id `${drv.id}` in its manifest.json; they must match"
  ) { "rem.taskbar" = plugin ./rem.taskbar; };
}
