# Hyprland, system side: the compositor started through UWSM, the session's environment, portals
# and keyboard rules. Its config is on the user side (home/rem-desktop/hyprland.nix).
{
  lib,
  config,
  pkgs,
  ownPkgs,
  ...
}:

{
  config = lib.mkIf config.rem.desktop.enable {
    # Hyprland from nixpkgs, started through UWSM (a systemd graphical session); the shell launches
    # apps with `uwsm-app`.
    programs.hyprland = {
      enable = true;
      withUWSM = true;
    };

    # Omarchy's Hyprland config (default/hypr) and its scripts find everything else through
    # OMARCHY_PATH.
    environment.sessionVariables = {
      OMARCHY_PATH = "${ownPkgs.omarchy}/share/omarchy";
      # Chromium/Electron apps natively on Wayland.
      NIXOS_OZONE_WL = "1";
    };

    # Portals as Omarchy sets them (config/xdg-desktop-portal/hyprland-portals.conf): Folio is
    # the file chooser, gnome-keyring the secret portal.
    xdg.portal = {
      extraPortals = [
        pkgs.xdg-desktop-portal-gtk
        ownPkgs.folio
      ];
      config.hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [
          "folio"
          "gtk"
        ];
        "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
      };
    };

    # Omarchy's XKB option (Shift + Caps Lock is Compose), which its Hyprland config sets on
    # every layout; libxkbcommon reads /etc/xkb before the system rules.
    environment.etc."xkb/rules/evdev".source = "${ownPkgs.omarchySrc}/etc/xkb/rules/evdev";
    environment.etc."xkb/symbols/omarchy".source = "${ownPkgs.omarchySrc}/etc/xkb/symbols/omarchy";

    # The power button opens Omarchy's system menu (its XF86PowerOff binding) instead of powering
    # off (Omarchy: etc/systemd/logind.conf.d/10-ignore-power-button.conf).
    services.logind.settings.Login.HandlePowerKey = lib.mkDefault "ignore";
  };
}
