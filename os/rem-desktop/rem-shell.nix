# Omarchy's shell (Quickshell), system side: the Omarchy package with its scripts and user
# units, the lock screen's PAM service and the services and tools the shell uses.
{
  config,
  lib,
  pkgs,
  ownPkgs,
  ...
}:

{
  config = lib.mkIf config.rem.desktop.enable {
    environment.systemPackages = [
      ownPkgs.omarchy
      pkgs.libnotify # notify-send
      pkgs.libsecret # secret-tool
      # gtk-launch: the launcher and dock start apps with `uwsm-app -- gtk-launch <id>.desktop`,
      # which UWSM resolves in the session PATH, not the shell's.
      pkgs.gtk3
    ];

    # Omarchy's user units from its package (pkgs/omarchy), started with the session as Omarchy's
    # first run enables them.
    systemd.packages = [ ownPkgs.omarchy ];
    systemd.user.timers.omarchy-clock-resync.wantedBy = [ "graphical-session.target" ];

    # The lock screen authenticates against this PAM service (shell/plugins/lock); a plain login
    # stack (pam_unix) is what it needs.
    security.pam.services.omarchy-lock-password = { };

    # Promptless DRM screen recording via setcap wrapper (/run/wrappers/bin/gsr-kms-server).
    programs.gpu-screen-recorder.enable = true;

    # Removable drives, mounted at login and on hotplug by omarchy-drive-automount.
    services.udisks2.enable = true;

    # Battery and power profiles in the bar.
    services.upower.enable = lib.mkDefault true;
    services.power-profiles-daemon.enable = lib.mkDefault true;
  };
}
