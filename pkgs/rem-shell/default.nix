# rem's Omarchy shell plugins. `plugin src` checks a plugin folder the way `omarchy plugin
# validate` does, plus that it never calls pacman or yay (neither exists here), and gives a
# derivation with `$out/id` (its manifest id) and `$out/plugin` (a link to the source).
# home/rem-shell.nix links each one into ~/.config/omarchy/plugins/<id>.
#
# Only Omarchy's light source is used, so home/ never evaluates Qt, Quickshell or Hyprland.
# An external plugin is a flake input with `flake = false`, passed as `plugin inputs.<name>`.
{
  runCommand,
  omarchySrc,
  bash,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  jq,
}:

let
  plugin =
    src:
    runCommand "rem-shell-plugin-${baseNameOf src}"
      {
        inherit src;
        nativeBuildInputs = [
          bash
          coreutils
          findutils
          gnugrep
          gnused
          jq
        ];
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

        mkdir -p $out
        jq -j .id "$src/manifest.json" > $out/id
        ln -s "$src" $out/plugin
      '';
in
{
  inherit plugin;

  # rem's own plugins, each its own derivation.
  plugins = {
    "rem.taskbar" = plugin ./rem.taskbar;
  };
}
