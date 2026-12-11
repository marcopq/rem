# rem's side of Omarchy's shell (Quickshell): the shell plugins from pkgs/rem-plugins and Omarchy's
# menu.
#
# The layout, ~/.config/omarchy/shell.json, is the shell's own file (the bar, Setup,
# `omarchy plugin` and `omarchy dock` rewrite it): it is configured from the desktop and saved in
# the user's user/config/omarchy/shell.json with `rem-config-sync`; rem's default is
# ../config/omarchy/shell.json (../rem-config.nix seeds it). Its format is docs/omarchy-shell.md in
# Omarchy. rem's default holds, among the rest:
# - which plugins are on: a rem.* plugin linked here runs only once shell.json lists it (in
#   bar.layout, like rem.taskbar, or in plugins; enable a new one with `omarchy plugin enable
#   <id>`, then `rem-config-sync`), and the built-ins in disabledPlugins are off
#   (shell/services/PluginRegistry.qml isEnabled). Off here: omarchy.agents, local-models and
#   dev-gallery (coding agents use T3 Code), fingerprint and remote-session.
# - idle: screensaver and lock 0 disable each one (shell/plugins/services/idle/Service.qml):
#   Omarchy's screensaver is not packaged and the screen never locks on idle. The screen still
#   turns off when idle: services.hypridle in ./hyprland.nix.
# - dock.visibility "off": the bar's taskbar (rem.taskbar) replaces the dock, which never maps its
#   window (DockModel.js normalizeVisibility, DockWindow.qml `present`). The dock plugin stays
#   enabled: it holds the app grid that Menu > Apps and Super+Alt+Space open (`omarchy.dock apps`).
#
# The text size, ~/.config/omarchy/shell.toml (the user's override over the theme's, watched
# live), is kept the same way (../config/omarchy/shell.toml). `omarchy display text size` rewrites only
# its `[font] base-size`, keeping the rest. `body = 14` is the shell's normal text, also the bar's
# clock, workspace numbers and rem.taskbar's app name (upstream 12, from base-size).
#
# The shell reloads on every event in ~/.config/omarchy/plugins, so plugin links are only touched
# when something actually changes; a new version of a plugin restarts the shell (remShellRestart).
{
  config,
  lib,
  ownPkgs,
  ...
}:

let

  # The plugins linked into ~/.config/omarchy/plugins. An external one is
  # `ownPkgs.rem-plugins.plugin remInputs.<name>` (a rem flake input with `flake = false`).
  plugins = lib.attrValues ownPkgs.rem-plugins.plugins;

  # The plugins the saved shell.json (the user's copy, else rem's) turns on, where the shell looks
  # (PluginRegistry.qml findEntryLocation): the selected bar, any bar section and `plugins`. An
  # entry is an id or an object with one.
  saved = lib.importJSON config.rem.config.files."omarchy/shell.json";
  entryId = entry: if builtins.isString entry then entry else entry.id or "";
  listedPlugins =
    lib.optional (saved.bar ? id) saved.bar.id
    ++ map entryId (lib.concatLists (lib.attrValues (saved.bar.layout or { })))
    ++ map entryId (saved.plugins or [ ]);

  pluginDir = "${config.xdg.configHome}/omarchy/plugins";
  # Outside pluginDir, which the shell watches.
  managedList = "${config.xdg.configHome}/omarchy/.rem-shell-managed";
  # Qt's cache of compiled QML, keyed by file path and checked by modification time. Every file
  # in the store has the same time, so a new version of a plugin at the same path looks unchanged.
  qmlCache = "${config.xdg.cacheHome}/quickshell/qmlcache";
in
{
  config = lib.mkIf config.rem.desktop.enable {
    # A linked plugin the saved shell.json does not list stays off on a new install.
    warnings = map (
      drv:
      "rem-shell: ${drv.id} is installed but the saved shell.json does not turn it on: "
      + "enable it (`omarchy plugin enable ${drv.id}`), then `rem-config-sync`."
    ) (lib.filter (drv: !lib.elem drv.id listedPlugins) plugins);

    # Omarchy's menu extension (loaded live over pkgs/omarchy's empty base menu).
    xdg.configFile."omarchy/extensions/omarchy-menu.jsonc" = {
      source = ./rem-shell/omarchy-menu.jsonc;
      onChange = "/run/current-system/sw/bin/omarchy-menu refresh 2>/dev/null || true";
    };

    # Links each plugin as pluginDir/<id> (a home.file link would be rewritten every generation,
    # reloading every plugin). Reconcile only: a right link is left alone, a real directory or file
    # there (a plugin being developed, or one from `omarchy plugin add`) is the user's, and links
    # of plugins no longer declared are removed.
    home.activation.remShellPlugins = lib.hm.dag.entryAfter [ "remConfigSeed" ] ''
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
          fi
        done <"$remShellPlugins_managedList"
      fi
      if [ -z "''${DRY_RUN:-}" ] && ! printf '%s' "$remShellPlugins_declared" | cmp -s - "$remShellPlugins_managedList"; then
        printf '%s' "$remShellPlugins_declared" >"$remShellPlugins_managedList"
      fi
    '';

    # A replaced plugin needs a shell restart: its reload (on any change in pluginDir) would get the
    # old code back from Qt's cache (see qmlCache). The cache is only a speed-up; Qt rebuilds it.
    home.activation.remShellRestart = lib.hm.dag.entryAfter [ "remShellPlugins" ] ''
      if [ -n "$remShellPluginsReplaced" ]; then
        run rm -rf ${lib.escapeShellArg qmlCache}
        if [ -z "''${DRY_RUN:-}" ] && /run/current-system/sw/bin/omarchy-shell shell ping >/dev/null 2>&1; then
          echo "remShellRestart: a shell plugin changed; restarting Omarchy's shell"
          /run/current-system/sw/bin/omarchy-restart-shell >/dev/null 2>&1 || true
        fi
      fi
    '';
  };
}
