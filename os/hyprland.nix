# Hyprland session with Omarchy's Quickshell shell (bar, dock, launcher, notifications, OSD,
# lock screen, idle, polkit agent, wallpaper) and Omarchy's apps, without KDE. System side:
# compositor, the shell and the Qt apps (they have to match the system's Qt), GTK/Qt/icon/
# cursor themes, gnome-keyring, PAM for the lock screen, portals, fonts and the services the
# shell reads, and Omarchy's login screen on greetd. The user side is home/rem-desktop.nix.
{
  lib,
  pkgs,
  ownPkgs,
  ...
}:

let
  # Login screen palette (Navy). Kept independent from pkgs/omarchy-theme so session theme
  # and wallpaper edits apply via `nh home switch` without touching /run/current-system.
  greeterColors = pkgs.writeText "omarchy-login-colors" ''
    background=#171c2b
    foreground=#dee4f2
    accent=#3daee9
    error=#da4453
  '';
in
{
  # Hyprland from nixpkgs, started through UWSM (a systemd graphical session); the shell launches
  # apps with `uwsm-app`.
  programs.hyprland = {
    enable = true;
    withUWSM = true;
  };

  # Promptless DRM screen recording via setcap wrapper (/run/wrappers/bin/gsr-kms-server).
  programs.gpu-screen-recorder.enable = true;

  # Omarchy's Hyprland config (default/hypr, loaded by home/hyprland/hyprland.lua) and its
  # scripts find everything else through OMARCHY_PATH.
  environment.sessionVariables = {
    OMARCHY_PATH = "${ownPkgs.omarchy}/share/omarchy";
    # Chromium/Electron apps natively on Wayland.
    NIXOS_OZONE_WL = "1";
  };

  # Omarchy's envs.lua sets QT_QPA_PLATFORMTHEME=qtengine; Qt finds that plugin only through
  # QT_PLUGIN_PATH (as nixarchy does).
  environment.profileRelativeSessionVariables.QT_PLUGIN_PATH = [ "/lib/qt-6/plugins" ];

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

  # xdg-terminal-exec reads Omarchy's hyprland-xdg-terminals.list (foot) from here.
  environment.pathsToLink = [ "/share/xdg-terminal-exec" ];

  environment.systemPackages = [
    ownPkgs.omarchy
    # Omarchy's apps: foot as the terminal, Folio as the file manager, Omasnap for screenshots.
    pkgs.foot
    pkgs.xdg-terminal-exec
    ownPkgs.folio
    ownPkgs.omacalc
    ownPkgs.omasnap
    ownPkgs.omaview
    pkgs.hyprpicker # color picker invoked directly by Hyprland keybindings
    pkgs.hyprsunset # nightlight launched by uwsm-app from session PATH
    pkgs.libnotify # notify-send
    pkgs.libsecret # secret-tool
    # gtk-launch: the launcher and dock start apps with `uwsm-app -- gtk-launch <id>.desktop`,
    # which UWSM resolves in the session PATH, not the shell's.
    pkgs.gtk3
    # Themes as Omarchy uses them: Adwaita icons (and the cursor, home/rem-theme.nix), Adwaita-dark
    # for GTK 3, qtengine (Qt platform theme reading the current theme's colours) and WebP/TIFF
    # codecs (via QT_PLUGIN_PATH).
    pkgs.adwaita-icon-theme
    pkgs.gnome-themes-extra
    pkgs.qtengine
    pkgs.qt6.qtimageformats
  ];

  # Omarchy's user units from its package (pkgs/omarchy), started with the session as Omarchy's
  # first run enables them.
  systemd.packages = [ ownPkgs.omarchy ];
  systemd.user.timers.omarchy-clock-resync.wantedBy = [ "graphical-session.target" ];

  # The power button opens Omarchy's system menu (its XF86PowerOff binding) instead of powering
  # off (Omarchy: etc/systemd/logind.conf.d/10-ignore-power-button.conf).
  services.logind.settings.Login.HandlePowerKey = "ignore";
  # Shutdown waits 5s (system) and 2s (user session) for a unit that ignores SIGTERM, not 90s
  # (Omarchy: etc/systemd/{system,user}.conf.d/10-faster-shutdown.conf).
  systemd.settings.Manager.DefaultTimeoutStopSec = "5s";
  systemd.user.settings.Manager.DefaultTimeoutStopSec = "2s";

  # A runaway app is killed before the desktop thrashes, as in Omarchy. systemd-oomd acts once
  # half of a 10s window has been spent stalled on memory, for 20s straight (Omarchy:
  # etc/systemd/oomd.conf.d/10-omarchy.conf).
  systemd.oomd.settings.OOM = {
    DefaultMemoryPressureDurationSec = "20s";
    DefaultMemoryPressureLimit = "50%";
  };
  # Only the apps started through uwsm-app (app.slice) may be killed, never the compositor
  # (Omarchy: default/systemd/user/app.slice.d/10-oomd.conf).
  systemd.user.units."app.slice" = {
    overrideStrategy = "asDropin";
    text = ''
      [Slice]
      ManagedOOMMemoryPressure=kill
      ManagedOOMSwap=kill
    '';
  };
  # Hyprland, the shell, PipeWire and the portals (session.slice) stay out of swap and get 5×
  # the CPU weight, so the desktop keeps responding under app load (Omarchy:
  # etc/systemd/user/session.slice.d/10-omarchy.conf).
  systemd.user.units."session.slice" = {
    overrideStrategy = "asDropin";
    text = ''
      [Slice]
      MemorySwapMax=0
      CPUWeight=500
    '';
  };

  # Login manager: greetd with Omarchy's login screen (Hyprland + the Quickshell greeter, run as
  # `greeter`) for marco, with the Spanish layout and the Navy theme's colours.
  # It starts Hyprland through UWSM. Logging in with the password (no autologin) is what unlocks
  # gnome-keyring, through greetd's own PAM service. Ported from nixarchy (github
  # olafkfreund/nixarchy, MIT), its modules/greetd.nix default_session.
  services.greetd = {
    enable = true;
    settings.default_session = {
      user = "greeter";
      command = lib.escapeShellArgs [
        "${ownPkgs.omarchy}/libexec/omarchy-greetd"
        "marco"
        "${ownPkgs.omarchy}/libexec/omarchy-greetd-session"
        "${greeterColors}"
        "es"
        ""
      ];
    };
  };

  # Secret service (libsecret, browsers), unlocked with the login password: the module adds
  # pam_gnome_keyring to the `login` PAM stack, which greetd's includes.
  services.gnome.gnome-keyring.enable = true;

  # The lock screen authenticates against this PAM service (shell/plugins/lock); a plain login
  # stack (pam_unix) is what it needs.
  security.pam.services.omarchy-lock-password = { };

  # Removable drives, mounted at login and on hotplug by omarchy-drive-automount.
  services.udisks2.enable = true;

  # Battery and power profiles in the bar.
  services.upower.enable = lib.mkDefault true;
  services.power-profiles-daemon.enable = lib.mkDefault true;

  # The shell draws with the `monospace` fontconfig alias and Nerd Font / Omarchy glyphs;
  # qtengine's config names Adwaita Sans for Qt apps.
  fonts.packages = [
    pkgs.nerd-fonts.jetbrains-mono
    pkgs.adwaita-fonts
    ownPkgs.omarchy # omarchy.ttf
  ];
  fonts.fontconfig.defaultFonts.monospace = [ "JetBrainsMono Nerd Font" ];
}
