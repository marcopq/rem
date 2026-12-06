# Hyprland + Omarchy, user side: the Hyprland entry file (Omarchy's config plus this machine's
# overrides), the files Omarchy's apps read from ~/.config, GTK settings, and the static theme
# and wallpaper. The system side (compositor, shell, apps, themes, keyring) is os/hyprland.nix.
#
# Files the desktop itself rewrites (the shell's layout, qtengine's config, the keyboard
# layout) are only seeded: copied once when missing, so changes made in the desktop survive
# `nh home switch`. Delete one to get the default back.
{
  config,
  lib,
  pkgs,
  inputs,
  hostName,
  ...
}:

let
  # Only the light theme derivation (no Qt, Hyprland or Quickshell evaluated in home/).
  ownPkgs = import ../pkgs { inherit pkgs inputs hostName; };
  theme = "${ownPkgs.omarchy-theme}/${ownPkgs.omarchy-theme.themePath}";

  # The shell's layout, a trimmed copy of upstream's config/omarchy/shell.json. Format:
  # docs/omarchy-shell.md in Omarchy. Built-in plugins run unless listed in disabledPlugins;
  # bar widgets show only where the layout places them.
  shellConfig = {
    version = 1;
    idle = {
      # 0 disables each one (shell/plugins/services/idle/Service.qml). The screen still turns
      # off when idle: services.hypridle below.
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
      # Upstream's pins that are packaged here.
      pinned = [
        "folio"
        "omarchy-browser"
        "omarchy-terminal"
      ];
    };
    # Everything outside the essential desktop.
    disabledPlugins = [
      "omarchy.agents"
      "omarchy.local-models"
      "omarchy.reminders"
      "omarchy.clipboard"
      "omarchy.emojis"
      "omarchy.image-picker"
      "omarchy.dev-gallery"
      "omarchy.disk-speedtest"
      "omarchy.speedtest"
      "omarchy.wifiqr"
      "omarchy.fingerprint"
      "omarchy.nightlight"
      "omarchy.remote-session"
      "omarchy.battery"
      "omarchy.media"
    ];
    plugins = [ ];
  };

  shellSeedFile = pkgs.writeText "shell.json" (builtins.toJSON shellConfig);
  shellManagedFile = pkgs.writeText "shell-managed.json" (
    builtins.toJSON { inherit (shellConfig) disabledPlugins plugins; }
  );

  # Defaults for the seeded files: target (under ~/.config) -> source.
  seeds = {
    # Omarchy's theme switcher rewrites it (omarchy-theme-set-qt).
    "qtengine/config.json" = "${inputs.omarchy}/config/qtengine/config.json";
    # The keyboard layout Omarchy's Hyprland config reads (default/hypr/keyboard.lua): Spanish.
    "omarchy/keyboard-layouts" = pkgs.writeText "keyboard-layouts" ''
      XKBLAYOUT=es
    '';
  };
in
{
  # Omarchy's config from the package, then the overrides in this file.
  xdg.configFile."hypr/hyprland.lua".source = ./hyprland/hyprland.lua;

  # foot reads Omarchy's settings, which include the current theme's colours.
  xdg.configFile."foot/foot.ini".source = "${inputs.omarchy}/config/foot/foot.ini";

  # Omarchy's menu extension (loaded live over pkgs/omarchy's empty base menu).
  xdg.configFile."omarchy/extensions/omarchy-menu.jsonc" = {
    source = ./hyprland/omarchy-menu.jsonc;
    onChange = "/run/current-system/sw/bin/omarchy-menu refresh 2>/dev/null || true";
  };

  # Copy each seed when its target is missing, or is still a link into the store (left by an
  # older generation that managed the file). For shell.json, also merge Nix-managed plugin lists
  # while keeping bar/dock/idle tweaks made in the UI.
  home.activation.seedOmarchyFiles = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.concatStrings (
      lib.mapAttrsToList (target: source: ''
        dest=${lib.escapeShellArg "${config.xdg.configHome}/${target}"}
        if [ ! -e "$dest" ] || [[ "$(readlink "$dest" 2>/dev/null || true)" == /nix/store/* ]]; then
          run mkdir -p "$(dirname "$dest")"
          run rm -f "$dest"
          run install -m644 ${source} "$dest"
        fi
      '') seeds
    )
    + ''
      shellDest=${lib.escapeShellArg "${config.xdg.configHome}/omarchy/shell.json"}
      if [ ! -e "$shellDest" ] || [[ "$(readlink "$shellDest" 2>/dev/null || true)" == /nix/store/* ]]; then
        run mkdir -p "$(dirname "$shellDest")"
        run rm -f "$shellDest"
        run install -m644 ${shellSeedFile} "$shellDest"
      fi
      if [ -z "''${DRY_RUN:-}" ]; then
        shellTmp=$(mktemp "$(dirname "$shellDest")/shell.json.tmp.XXXXXX")
        if ${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$shellDest" ${shellManagedFile} >"$shellTmp"; then
          chmod 644 "$shellTmp"
          mv -f "$shellTmp" "$shellDest"
        else
          rm -f "$shellTmp"
          echo "seedOmarchyFiles: invalid $shellDest, left as is" >&2
        fi
      fi
    ''
  );

  xdg.mimeApps.defaultApplications = {
    "inode/directory" = [ "folio.desktop" ];
    "image/png" = [ "omaview.desktop" ];
    "image/jpeg" = [ "omaview.desktop" ];
    "image/gif" = [ "omaview.desktop" ];
    "image/webp" = [ "omaview.desktop" ];
    "image/bmp" = [ "omaview.desktop" ];
    "image/tiff" = [ "omaview.desktop" ];
    "image/svg+xml" = [ "omaview.desktop" ];
    "image/x-icon" = [ "omaview.desktop" ];
    "image/x-tga" = [ "omaview.desktop" ];
    "image/x-portable-pixmap" = [ "omaview.desktop" ];
    "image/x-portable-graymap" = [ "omaview.desktop" ];
    "image/x-portable-bitmap" = [ "omaview.desktop" ];
    "image/x-xbitmap" = [ "omaview.desktop" ];
    "image/x-xpixmap" = [ "omaview.desktop" ];
    "image/heif" = [ "omaview.desktop" ];
    "image/heic" = [ "omaview.desktop" ];
    "image/avif" = [ "omaview.desktop" ];
    "image/jxl" = [ "omaview.desktop" ];
  };

  # GTK as omarchy-theme-set-gnome leaves it for a dark theme: Adwaita-dark (GTK 3), dark
  # libadwaita, Adwaita icons. Plus the cursor.
  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "Adwaita-dark";
    icon-theme = "Adwaita";
    cursor-theme = "Bibata-Modern-Classic";
    cursor-size = 24;
  };

  # What omarchy-theme-set would leave behind, fixed to one theme (pkgs/omarchy-theme/navy).
  home.file.".local/state/omarchy/current/theme".source = theme;
  home.file.".local/state/omarchy/current/theme.name".text = ownPkgs.omarchy-theme.themeName;
  home.file.".local/state/omarchy/current/background".source = "${theme}/backgrounds/navy.png";

  # Screen off after 10 minutes idle (the shell never locks, see shellConfig.idle). A key press
  # or mouse move turns it back on (Omarchy's input.lua: key_press/mouse_move_enables_dpms).
  # Started with the session's graphical-session.target (the default systemdTarget), which UWSM
  # reaches once Hyprland is up.
  services.hypridle = {
    enable = true;
    settings = {
      # The shell owns org.freedesktop.ScreenSaver for app inhibits
      # (shell/plugins/services/idle/screensaver.py); hypridle must not claim the same name.
      # Wayland idle inhibitors and Omarchy's idle_inhibit window rules still apply.
      general.ignore_dbus_inhibit = true;
      listener = [
        {
          timeout = 600;
          on-timeout = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
        }
      ];
    };
  };
}
