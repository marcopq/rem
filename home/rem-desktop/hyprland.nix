# Hyprland, user side: the entry file (Omarchy's config plus this machine's overrides), the
# keyboard layout and screen-off on idle. The system side is os/rem-desktop/hyprland.nix.
{
  lib,
  config,
  pkgs,
  osConfig,
  remLib,
  ...
}:

let
  inherit (osConfig.services.xserver) xkb;
in

{
  config = lib.mkIf config.rem.desktop.enable {
    # Omarchy's config from the package, then the overrides in this file.
    xdg.configFile."hypr/hyprland.lua".source = ./hyprland/hyprland.lua;

    # The keyboard layout Omarchy's config reads (default/hypr/keyboard.lua) and its keyboard
    # settings rewrite: seeded from the login screen's layout (services.xserver.xkb, set in the
    # user's user/os.nix), so the layout is written in one place. Without this file Omarchy falls
    # back to XKBLAYOUT in /etc/vconsole.conf, which NixOS does not write.
    home.activation.remKeyboardLayouts = lib.hm.dag.entryAfter [ "linkGeneration" ] (
      remLib.seedFile {
        target = "${config.xdg.configHome}/omarchy/keyboard-layouts";
        source = pkgs.writeText "keyboard-layouts" (
          "XKBLAYOUT=${xkb.layout}\n" + lib.optionalString (xkb.variant != "") "XKBVARIANT=${xkb.variant}\n"
        );
      }
    );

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
