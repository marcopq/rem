# Hyprland, user side: the entry file (Omarchy's config plus this machine's overrides), the
# keyboard layout and screen-off on idle. The system side is os/hyprland.nix.
{
  config,
  lib,
  pkgs,
  remLib,
  ...
}:

{
  # Omarchy's config from the package, then the overrides in this file.
  xdg.configFile."hypr/hyprland.lua".source = ./hyprland/hyprland.lua;

  # The keyboard layout Omarchy's Hyprland config reads (default/hypr/keyboard.lua): Spanish.
  # Only seeded: Omarchy's keyboard settings rewrite it. Delete it to get this default back.
  home.activation.seedKeyboardLayouts = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    remLib.seedFile {
      target = "${config.xdg.configHome}/omarchy/keyboard-layouts";
      source = pkgs.writeText "keyboard-layouts" ''
        XKBLAYOUT=es
      '';
    }
  );

  # Screen off after 10 minutes idle (the shell never locks: `idle` in the saved shell.json, see
  # ./rem-shell.nix). A key press or mouse move turns it back on (Omarchy's input.lua:
  # key_press/mouse_move_enables_dpms). Started with the session's graphical-session.target (the
  # default systemdTarget), which UWSM reaches once Hyprland is up.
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
