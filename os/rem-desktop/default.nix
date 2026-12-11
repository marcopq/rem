# rem's desktop, system side: Hyprland with Omarchy's Quickshell shell (bar, dock, launcher,
# notifications, OSD, lock screen, idle, polkit agent, wallpaper) and Omarchy's apps, without KDE.
# This file holds Omarchy's apps and the login screen and imports the other pieces; the user
# side is home/rem-desktop, with the same pieces.
{
  config,
  lib,
  pkgs,
  ownPkgs,
  ...
}:

let
  # Login screen palette (Navy). Kept independent from pkgs/omarchy-theme so session theme
  # and wallpaper edits apply via `rem-switch home` without touching /run/current-system.
  greeterColors = pkgs.writeText "omarchy-login-colors" ''
    background=#171c2b
    foreground=#dee4f2
    accent=#3daee9
    error=#da4453
  '';
in
{
  imports = [
    ./hyprland.nix
    ./rem-shell.nix
    ./rem-theme.nix
  ];

  options.rem.desktop.enable =
    lib.mkEnableOption "rem's desktop (Hyprland with Omarchy's shell and apps)"
    // {
      default = true;
    };

  config = lib.mkIf config.rem.desktop.enable {
    # xdg-terminal-exec reads Omarchy's hyprland-xdg-terminals.list (foot) from here.
    environment.pathsToLink = [ "/share/xdg-terminal-exec" ];

    # Omarchy's apps (system-wide, like the rest of the desktop): foot as the terminal,
    # Folio as the file manager, Omacalc, Omasnap for screenshots, Omaview for images, and the
    # tools its keybindings and menu start.
    environment.systemPackages = [
      pkgs.foot
      pkgs.xdg-terminal-exec
      ownPkgs.folio
      ownPkgs.omacalc
      ownPkgs.omasnap
      ownPkgs.omaview
      pkgs.hyprpicker # color picker invoked directly by Hyprland keybindings
      pkgs.hyprsunset # nightlight launched by uwsm-app from session PATH
    ];

    # Login manager: greetd with Omarchy's login screen (Hyprland + the Quickshell greeter, run as
    # `greeter`) for rem.user, with the login keyboard layout and the Navy theme's colours.
    # It starts Hyprland through UWSM. Logging in with the password (no autologin) is what unlocks
    # gnome-keyring, through greetd's own PAM service. Ported from nixarchy (github
    # olafkfreund/nixarchy, MIT), its modules/greetd.nix default_session.
    services.greetd = {
      enable = true;
      settings.default_session = {
        user = "greeter";
        command = lib.escapeShellArgs [
          "${ownPkgs.omarchy}/libexec/omarchy-greetd"
          config.rem.user
          "${ownPkgs.omarchy}/libexec/omarchy-greetd-session"
          "${greeterColors}"
          config.services.xserver.xkb.layout
          config.services.xserver.xkb.variant
        ];
      };
    };

    # Secret service (libsecret, browsers), unlocked with the login password: the module adds
    # pam_gnome_keyring to the `login` PAM stack, which greetd's includes.
    services.gnome.gnome-keyring.enable = true;
  };
}
