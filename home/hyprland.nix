# Hyprland + Omarchy shell, user side: the Hyprland Lua config, the shell's layout
# (~/.config/omarchy/shell.json) and its static theme and wallpaper. The system side
# (compositor, shell package, PAM, fonts) is os/hyprland.nix.
{
  pkgs,
  inputs,
  ...
}:

let
  # Same derivation os/hyprland.nix installs; only its theme files are used here.
  omarchy-shell = pkgs.callPackage ../pkgs/omarchy-shell { src = inputs.omarchy; };
  theme = "${omarchy-shell}/${omarchy-shell.themePath}";

  # The shell's layout. Format: docs/omarchy-shell.md in Omarchy. Built-in plugins run unless
  # listed in disabledPlugins; bar widgets show only where the layout places them.
  shellConfig = {
    version = 1;
    idle = {
      screensaver = 0; # Omarchy's screensaver is not packaged
      lock = 300;
    };
    bar = {
      position = "top";
      background = "none";
      layout = {
        left = [
          { id = "omarchy.menu"; }
          { id = "omarchy.workspaces"; }
        ];
        centerBegin = [
          {
            id = "omarchy.indicators";
            items = [
              "Dnd"
              "StayAwake"
            ];
          }
        ];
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
          { id = "omarchy.power"; }
        ];
      };
    };
    dock = {
      position = "bottom";
      background = "auto";
      pinned = [
        "org.kde.konsole"
        "brave-origin"
        "org.kde.dolphin"
        "systemsettings"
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
in
{
  xdg.configFile."hypr/hyprland.lua".source = ./hyprland/hyprland.lua;

  # Nix owns this file: layout changes made in the shell (dragging widgets, `omarchy bar …`)
  # last until the next `nh home switch`. Make them permanent above.
  xdg.configFile."omarchy/shell.json" = {
    text = builtins.toJSON shellConfig;
    force = true;
  };

  # What omarchy-theme-set would leave behind, fixed to one theme.
  home.file.".local/state/omarchy/current/theme".source = theme;
  home.file.".local/state/omarchy/current/theme.name".text = "tokyo-night";
  home.file.".local/state/omarchy/current/background".source =
    "${theme}/backgrounds/1-nineish-dark-gray.png";
}
