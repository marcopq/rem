# rem's side of Omarchy's shell (Quickshell): the layout in ~/.config/omarchy/shell.json, the text
# size in ~/.config/omarchy/shell.toml, the shell plugins from pkgs/rem-plugins and the settings
# applied to them, and Omarchy's menu. Imported by home/rem-desktop.nix.
#
# shell.json is the shell's own file (the bar, Setup, `omarchy plugin` and `omarchy dock` rewrite
# it), so it is only seeded when missing. Plugin and dock settings are applied through Omarchy's
# own commands by rem-shell-apply, once each (a marker per action in ~/.local/state/rem/applied),
# so what the user changes afterwards sticks. It runs at login (Omarchy's post-boot hook) and,
# best-effort, on switch. The shell reloads on every write to shell.json and on any event in
# ~/.config/omarchy/plugins, so both are only touched when something actually changes; a new
# version of a plugin restarts the shell (remShellRestart). The exception is a fresh seed: it
# clears the markers, so the first apply after it runs every action again, each rewriting
# shell.json once.
{
  config,
  lib,
  pkgs,
  ownPkgs,
  remLib,
  ...
}:

let

  # The plugins linked into ~/.config/omarchy/plugins. An external one is
  # `ownPkgs.rem-plugins.plugin inputs.<name>` (a flake input with `flake = false`).
  plugins = lib.attrValues ownPkgs.rem-plugins.plugins;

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
  # bar widgets show only where the layout places them. It already holds what `actions` sets,
  # so a fresh seed shows no disabled plugin or dock before rem-shell-apply runs.
  shellConfig = {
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
      # The bar's taskbar (rem.taskbar) replaces the dock. The dock plugin stays enabled: it
      # holds the app grid that Menu > Apps and Super+Alt+Space open (`omarchy.dock apps`).
      # "off" never maps its window (DockModel.js normalizeVisibility, DockWindow.qml `present`).
      visibility = dockVisibility;
    };
    inherit disabledPlugins;
  };
  dockVisibility = "off";

  # What rem-shell-apply runs, each once (pkgs/rem-cli/rem-shell-apply.sh): enable rem's plugins,
  # disable the unwanted built-ins, hide the dock. A new entry is applied on the next switch or
  # login; deleting its marker applies it again.
  actions =
    map (drv: "enable:${drv.id}") plugins
    ++ map (id: "disable:${id}") disabledPlugins
    ++ [ "dock-visibility:${dockVisibility}" ];
  apply = "${ownPkgs.rem-cli}/bin/rem-shell-apply";

  shellSeedFile = pkgs.writeText "shell.json" (builtins.toJSON shellConfig);

  # The user's override over the theme's shell.toml, watched live. `omarchy display text size`
  # rewrites only its `[font] base-size`, keeping the rest. `body` is the shell's normal text, also
  # the bar's clock, workspace numbers and rem.taskbar's app name (upstream 12, from base-size).
  shellTomlSeedFile = pkgs.writeText "shell.toml" ''
    [font]
    body = 14
  '';
  markerDir = "${config.xdg.stateHome}/rem/applied";

  pluginDir = "${config.xdg.configHome}/omarchy/plugins";
  # Outside pluginDir, which the shell watches.
  managedList = "${config.xdg.configHome}/omarchy/.rem-shell-managed";
  # Qt's cache of compiled QML, keyed by file path and checked by modification time. Every file
  # in the store has the same time, so a new version of a plugin at the same path looks unchanged.
  qmlCache = "${config.xdg.cacheHome}/quickshell/qmlcache";
in
{
  # Omarchy's menu extension (loaded live over pkgs/omarchy's empty base menu).
  xdg.configFile."omarchy/extensions/omarchy-menu.jsonc" = {
    source = ./rem-shell/omarchy-menu.jsonc;
    onChange = "/run/current-system/sw/bin/omarchy-menu refresh 2>/dev/null || true";
  };

  # A fresh shell.json starts over: every action is applied again.
  home.activation.remShellConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    remLib.seedFile {
      target = "${config.xdg.configHome}/omarchy/shell.json";
      source = shellSeedFile;
      onSeed = "run rm -rf ${lib.escapeShellArg markerDir}";
    }
  );

  home.activation.remShellToml = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    remLib.seedFile {
      target = "${config.xdg.configHome}/omarchy/shell.toml";
      source = shellTomlSeedFile;
    }
  );

  # Links each plugin as pluginDir/<id> (a home.file link would be rewritten every generation,
  # reloading every plugin). Reconcile only: a right link is left alone, a real directory or file
  # there (a plugin being developed, or one from `omarchy plugin add`) is the user's, and links
  # of plugins no longer declared are removed, with their `enable:` marker.
  home.activation.remShellPlugins = lib.hm.dag.entryAfter [ "remShellConfig" ] ''
    # Activation is one bash script: every variable here is prefixed to keep it apart.
    remShellPlugins_pluginDir=${lib.escapeShellArg pluginDir}
    remShellPlugins_managedList=${lib.escapeShellArg managedList}
    remShellPlugins_declared=""
    # Set when a plugin the shell may be running now points at another version.
    remShellPluginsReplaced=""
    [ -d "$remShellPlugins_pluginDir" ] || run mkdir -p "$remShellPlugins_pluginDir"
    ${lib.concatMapStrings (drv: ''
      remShellPlugins_id=${lib.escapeShellArg drv.id}
      remShellPlugins_target=$(readlink -f ${drv}/plugin)
      remShellPlugins_declared+="$remShellPlugins_id"$'\n'
      if [ -e "$remShellPlugins_pluginDir/$remShellPlugins_id" ] && [ ! -L "$remShellPlugins_pluginDir/$remShellPlugins_id" ]; then
        echo "remShellPlugins: $remShellPlugins_pluginDir/$remShellPlugins_id is not a link, left as is"
      elif [ "$(readlink "$remShellPlugins_pluginDir/$remShellPlugins_id" 2>/dev/null || true)" != "$remShellPlugins_target" ]; then
        [ -L "$remShellPlugins_pluginDir/$remShellPlugins_id" ] && remShellPluginsReplaced=1
        run ln -sfn "$remShellPlugins_target" "$remShellPlugins_pluginDir/$remShellPlugins_id"
      fi
    '') plugins}
    if [ -f "$remShellPlugins_managedList" ]; then
      while IFS= read -r remShellPlugins_old; do
        [ -n "$remShellPlugins_old" ] || continue
        if ! grep -qxF -- "$remShellPlugins_old" <<<"$remShellPlugins_declared" && [ -L "$remShellPlugins_pluginDir/$remShellPlugins_old" ]; then
          run rm -f "$remShellPlugins_pluginDir/$remShellPlugins_old"
          # So declaring it again enables it again.
          run rm -f ${lib.escapeShellArg markerDir}/"enable:$remShellPlugins_old"
        fi
      done <"$remShellPlugins_managedList"
    fi
    if [ -z "''${DRY_RUN:-}" ] && ! printf '%s' "$remShellPlugins_declared" | cmp -s - "$remShellPlugins_managedList"; then
      printf '%s' "$remShellPlugins_declared" >"$remShellPlugins_managedList"
    fi
  '';

  # Best-effort: only with the shell running, and a failure never stops the switch (the login
  # hook below tries again).
  home.activation.remShellApply = lib.hm.dag.entryAfter [ "remShellPlugins" ] ''
    if [ -z "''${DRY_RUN:-}" ]; then
      ${pkgs.coreutils}/bin/timeout 120 ${apply} ${lib.escapeShellArgs actions} ||
        echo "remShellApply: not every shell setting was applied; the next login tries again" >&2
    fi
  '';

  # A replaced plugin needs a shell restart: its reload (on any change in pluginDir) would get the
  # old code back from Qt's cache (see qmlCache). The cache is only a speed-up; Qt rebuilds it.
  home.activation.remShellRestart = lib.hm.dag.entryAfter [ "remShellApply" ] ''
    if [ -n "$remShellPluginsReplaced" ]; then
      run rm -rf ${lib.escapeShellArg qmlCache}
      if [ -z "''${DRY_RUN:-}" ] && /run/current-system/sw/bin/omarchy-shell shell ping >/dev/null 2>&1; then
        echo "remShellRestart: a shell plugin changed; restarting Omarchy's shell"
        /run/current-system/sw/bin/omarchy-restart-shell >/dev/null 2>&1 || true
      fi
    fi
  '';

  # Omarchy's autostart runs `omarchy-hook post-boot` at login, which runs each file here with
  # bash. --wait: the shell may still be starting.
  xdg.configFile."omarchy/hooks/post-boot.d/rem-shell-apply".text = ''
    exec ${apply} --wait ${lib.escapeShellArgs actions}
  '';
}
