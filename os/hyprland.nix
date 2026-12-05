# Hyprland session with Omarchy's Quickshell shell (bar, dock, launcher, notifications, OSD,
# lock screen, idle, polkit agent, wallpaper). System side: compositor, the shell package
# (Quickshell is Qt, so it has to match the system's Qt), PAM for the lock screen, fonts and
# the services the shell reads. The user side is home/hyprland.nix.
{
  lib,
  pkgs,
  inputs,
  ...
}:

let
  omarchy-shell = pkgs.callPackage ../pkgs/omarchy-shell { src = inputs.omarchy; };
in
{
  # Hyprland from nixpkgs, started through UWSM (a systemd graphical session); the shell launches
  # apps with `uwsm-app`.
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  # File pickers and other portals Hyprland's own portal does not implement.
  xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];

  environment.systemPackages = [
    omarchy-shell
    pkgs.libnotify # notify-send
    # gtk-launch: the launcher and dock start apps with `uwsm-app -- gtk-launch <id>.desktop`,
    # which UWSM resolves in the session PATH, not the shell's.
    pkgs.gtk3
  ];

  # The lock screen authenticates against this PAM service (shell/plugins/lock); a plain login
  # stack (pam_unix) is what it needs.
  security.pam.services.omarchy-lock-password = { };

  # Battery and power profiles in the bar (Plasma enables both too).
  services.upower.enable = lib.mkDefault true;
  services.power-profiles-daemon.enable = lib.mkDefault true;

  # The shell draws with the `monospace` fontconfig alias and Nerd Font / Omarchy glyphs.
  fonts.packages = [
    pkgs.nerd-fonts.jetbrains-mono
    omarchy-shell # omarchy.ttf
  ];
  fonts.fontconfig.defaultFonts.monospace = [ "JetBrainsMono Nerd Font" ];
}
