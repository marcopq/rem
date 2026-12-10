# Hyprland, user side: the entry file (Omarchy's config plus this machine's overrides) and
# screen-off on idle. The system side is os/rem-desktop/hyprland.nix. The keyboard layout Omarchy's
# config reads (~/.config/omarchy/keyboard-layouts) is configured from the desktop and
# kept in ./hyprland/keyboard-layouts with rem-sync.
{
  lib,
  config,
  ...
}:

{
  config = lib.mkIf config.rem.desktop.enable {
    # Omarchy's config from the package, then the overrides in this file.
    xdg.configFile."hypr/hyprland.lua".source = ./hyprland/hyprland.lua;

    # Screen off after 10 minutes idle (the shell never locks: `idle` in the saved shell.json, see
    # ./rem-shell.nix). A key press or mouse move turns it back on (Omarchy's input.lua:
    # key_press/mouse_move_enables_dpms). Started with the session's graphical-session.target (the
    # default systemdTarget), which UWSM reaches once Hyprland is up.
    services.hypridle = {
      enable = lib.mkDefault true;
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
  };
}
