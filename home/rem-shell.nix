# rem's side of Omarchy's shell (Quickshell): the layout in ~/.config/omarchy/shell.json and the
# shell plugins from pkgs/rem-shell. Imported by home/hyprland.nix.
#
# shell.json is the shell's own file (the bar, `omarchy plugin` and `omarchy bar` rewrite it), so
# it is only seeded when missing; on every switch just the keys in `managed` are merged in.
# The shell reloads on every write to shell.json and on any event in ~/.config/omarchy/plugins,
# so both are only touched when something actually changes.
{
  config,
  lib,
  pkgs,
  inputs,
  hostName,
  ...
}:

let
  # Only light derivations (no Qt, Hyprland or Quickshell evaluated in home/).
  ownPkgs = import ../pkgs { inherit pkgs inputs hostName; };
  jq = lib.getExe pkgs.jq;

  # The plugins linked into ~/.config/omarchy/plugins. An external one is
  # `ownPkgs.rem-shell.plugin inputs.<name>` (a flake input with `flake = false`).
  plugins = lib.attrValues ownPkgs.rem-shell.plugins;

  # Plugins irrelevant to this desktop (coding agents use T3 Code; no laptop battery/fingerprint).
  disabledPlugins = [
    "omarchy.agents"
    "omarchy.local-models"
    "omarchy.dev-gallery"
    "omarchy.fingerprint"
    "omarchy.remote-session"
    "omarchy.battery"
  ];

  # The first layout, a trimmed copy of upstream's config/omarchy/shell.json. Format:
  # docs/omarchy-shell.md in Omarchy. Built-in plugins run unless listed in disabledPlugins;
  # bar widgets show only where the layout places them.
  shellConfig = lib.recursiveUpdate {
    version = 1;
    idle = {
      # 0 disables each one (shell/plugins/services/idle/Service.qml). The screen still turns
      # off when idle: services.hypridle in home/hyprland.nix.
      screensaver = 0; # Omarchy's screensaver is not packaged
      lock = 0; # never lock on idle
    };
    bar = {
      position = "top";
      background = "none";
      layout = {
        left = [
          { id = "omarchy.menu"; }
          { id = "omarchy.workspaces"; }
          { id = "rem.taskbar"; }
        ];
        centerBegin = [ { id = "omarchy.indicators"; } ];
        center = [
          {
            id = "omarchy.clock";
            format = "dddd HH:mm";
            formatAlt = "d MMMM 'W'ww yyyy";
          }
        ];
        centerEnd = [ ];
        right = [
          { id = "omarchy.tray"; }
          { id = "omarchy.bluetooth"; }
          { id = "omarchy.audio"; }
          { id = "omarchy.network"; }
          { id = "omarchy.monitor"; }
          { id = "omarchy.power"; }
        ];
      };
    };
    dock = {
      position = "bottom";
      background = "auto";
      pinned = [
        "folio"
        "omarchy-browser"
        "omarchy-terminal"
      ];
    };
  } managed;

  # Merged into shell.json on every switch with jq's `*`: objects merge key by key, arrays are
  # replaced whole. `plugins` is left alone, since `omarchy plugin add` lists its plugins there.
  managed = {
    inherit disabledPlugins;
    # The bar's taskbar (rem.taskbar) replaces the dock. The dock plugin stays enabled: it
    # holds the app grid that Menu > Apps and Super+Alt+Space open (`omarchy.dock apps`).
    # "off" never maps its window (DockModel.js normalizeVisibility, DockWindow.qml `present`).
    dock.visibility = "off";
  };

  shellSeedFile = pkgs.writeText "shell.json" (builtins.toJSON shellConfig);
  shellManagedFile = pkgs.writeText "shell-managed.json" (builtins.toJSON managed);

  pluginDir = "${config.xdg.configHome}/omarchy/plugins";
  # Outside pluginDir, which the shell watches.
  managedList = "${config.xdg.configHome}/omarchy/.rem-shell-managed";
in
{
  home.activation.remShellConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    shellDest=${lib.escapeShellArg "${config.xdg.configHome}/omarchy/shell.json"}
    # Seeded when missing, or still a link into the store from an older generation.
    if [ ! -e "$shellDest" ] || [[ "$(readlink "$shellDest" 2>/dev/null || true)" == /nix/store/* ]]; then
      run mkdir -p "$(dirname "$shellDest")"
      run rm -f "$shellDest"
      run install -m644 ${shellSeedFile} "$shellDest"
    fi
    if [ -z "''${DRY_RUN:-}" ]; then
      shellTmp=$(mktemp "$(dirname "$shellDest")/shell.json.tmp.XXXXXX")
      if ! ${jq} -s '.[0] * .[1]' "$shellDest" ${shellManagedFile} >"$shellTmp"; then
        rm -f "$shellTmp"
        echo "remShellConfig: invalid $shellDest, left as is" >&2
      elif cmp -s "$shellTmp" "$shellDest"; then
        rm -f "$shellTmp"
      else
        chmod 644 "$shellTmp"
        mv -f "$shellTmp" "$shellDest"
      fi
    fi
  '';

  # Links each plugin as pluginDir/<id> (a home.file link would be rewritten every generation,
  # reloading every plugin). Reconcile only: a right link is left alone, a real directory there
  # (a plugin being developed, or one from `omarchy plugin add`) is the user's, and links of
  # plugins no longer declared are removed.
  home.activation.remShellPlugins = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    pluginDir=${lib.escapeShellArg pluginDir}
    managedList=${lib.escapeShellArg managedList}
    declared=""
    [ -d "$pluginDir" ] || run mkdir -p "$pluginDir"
    ${lib.concatMapStrings (drv: ''
      id=$(cat ${drv}/id)
      target=$(readlink -f ${drv}/plugin)
      declared+="$id"$'\n'
      if [ -d "$pluginDir/$id" ] && [ ! -L "$pluginDir/$id" ]; then
        echo "remShellPlugins: $pluginDir/$id is a real directory, left as is"
      elif [ "$(readlink "$pluginDir/$id" 2>/dev/null || true)" != "$target" ]; then
        run ln -sfn "$target" "$pluginDir/$id"
      fi
    '') plugins}
    if [ -f "$managedList" ]; then
      while IFS= read -r old; do
        [ -n "$old" ] || continue
        if ! grep -qxF -- "$old" <<<"$declared" && [ -L "$pluginDir/$old" ]; then
          run rm -f "$pluginDir/$old"
        fi
      done <"$managedList"
    fi
    if [ -z "''${DRY_RUN:-}" ] && ! printf '%s' "$declared" | cmp -s - "$managedList"; then
      printf '%s' "$declared" >"$managedList"
    fi
  '';
}
