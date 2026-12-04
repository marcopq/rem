{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  konveyorPkg = inputs.konveyor.packages.${pkgs.stdenv.hostPlatform.system}.konveyor;
  pluginId = konveyorPkg.passthru.pluginId;
  telemetryPluginId = konveyorPkg.passthru.telemetryPluginId;

  # Defaults for settings the user may change in System Settings. KDE already searches
  # ~/.nix-profile/etc/xdg (XDG_CONFIG_DIRS), below ~/.config, so a choice made in the GUI wins.
  kdeDefaults = pkgs.symlinkJoin {
    name = "kde-defaults";
    paths = lib.mapAttrsToList (file: text: pkgs.writeTextDir "etc/xdg/${file}" text) {
      # Power (AC): dim the screen after 15 min, turn it off after 30 (1 min when locked), never suspend.
      powerdevilrc = ''
        [AC][Display]
        DimDisplayWhenIdle=true
        DimDisplayIdleTimeoutSec=900
        TurnOffDisplayIdleTimeoutSec=1800
        TurnOffDisplayIdleTimeoutWhenLockedSec=60

        [AC][SuspendAndShutdown]
        AutoSuspendAction=0
      '';
      # Screen locker: no automatic locking, no lock on resume.
      kscreenlockerrc = ''
        [Daemon]
        Autolock=false
        Timeout=0
        LockOnResume=false
      '';
      # Mouse side buttons switch tabs (KWin rebinds them to Ctrl+PgDown / Ctrl+PgUp).
      kcminputrc = ''
        [ButtonRebinds][Mouse]
        ExtraButton1=Key,Ctrl+PgDown
        ExtraButton2=Key,Ctrl+PgUp
      '';
      # Start every login with an empty session. On Wayland, restored windows lose
      # their monitor and land wherever the cursor is.
      ksmserverrc = ''
        [General]
        loginMode=emptySession
      '';
    };
  };
in
{
  imports = [
    inputs.plasma-manager.homeModules.plasma-manager
  ];

  home.packages = [ kdeDefaults ];

  xdg.dataFile = {
    "color-schemes/KonveyorNavy.colors".source = ../dotfiles/color-schemes/KonveyorNavy.colors;
    "konsole/KonveyorNavy.colorscheme".source = ../dotfiles/konsole/KonveyorNavy.colorscheme;
    "konsole/Navy.profile".source = ../dotfiles/konsole/Navy.profile;
    "wallpapers/konveyor-navy.png".source = ../dotfiles/wallpapers/konveyor-navy.png;
    # Patched desktop containment from Konveyor (hides desktop widgets under windows).
    # plasmashell loads it, so it must match the running Plasma: it follows the system's copy
    # (updated by `nh os switch`), not the Konveyor pinned in this Home Manager generation.
    "plasma/plasmoids/org.kde.desktopcontainment".source =
      config.lib.file.mkOutOfStoreSymlink "/run/current-system/sw/share/konveyor/desktop-containment/org.kde.desktopcontainment";
  };

  programs.plasma = {
    enable = true;

    workspace = {
      colorScheme = "KonveyorNavy";
      theme = "default";
      wallpaper = "${../dotfiles/wallpapers/konveyor-navy.png}";
      windowDecorations = {
        library = "org.kde.breeze";
        theme = "Breeze";
      };
    };

    panels = [
      {
        location = "top";
        floating = false;
        height = 32;
        # GNOME-like: the clock sits between two expanding spacers, which Plasma centers on the panel.
        widgets = [
          "org.kde.plasma.kickoff"
          "org.kde.plasma.icontasks"
          { panelSpacer.expanding = true; }
          {
            digitalClock = {
              date = {
                enable = true;
                format.custom = "ddd d MMM";
                position = "besideTime";
              };
              time.format = "24h";
              font = {
                family = "Noto Sans";
                bold = true;
                # plasma-manager defaults to weight 50 (Qt5 scale); on Qt6 that renders as Thin.
                weight = 700;
                size = 10;
              };
            };
          }
          { panelSpacer.expanding = true; }
          "org.kde.plasma.systemtray"
        ];
      }
    ];

    configFile = {
      kdeglobals.General = {
        accentColorFromWallpaper = false;
        BrowserApplication = "brave-origin.desktop";
      };
      # Animations at 1/4 of the normal duration. Enforced: the speed slider has no such step
      # (it jumps from 0.5 to instant), so a GUI change could not be undone there.
      kdeglobals.KDE.AnimationDurationFactor = 0.25;
      breezerc.Windeco.TitleAlignment = "AlignLeft";
      konsolerc."Desktop Entry".DefaultProfile = "Navy.profile";
      kwinrc.Plugins = {
        "konveyor_effectEnabled" = false;
        "${pluginId}Enabled" = true;
        "process_monitor_telemetryEnabled" = false;
        "${telemetryPluginId}Enabled" = false;
        "shakecursorEnabled" = false;
      };
    };
  };

  # Seed ~/.config/konveyor/config.kdl once so Konveyor's System Settings UI can edit it later.
  home.activation.konveyorSeedConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -e "$HOME/.config/konveyor/config.kdl" ]; then
      run ${pkgs.coreutils}/bin/mkdir -p "$HOME/.config/konveyor"
      run ${pkgs.coreutils}/bin/install -m 644 ${../dotfiles/konveyor/config.kdl} "$HOME/.config/konveyor/config.kdl"
    fi
  '';

  # Same app menu refresh as os/plasma.nix does on `nh os switch`, for apps installed here.
  home.activation.plasmaAppMenu = lib.hm.dag.entryAfter [ "installPackages" ] ''
    run ${pkgs.coreutils}/bin/mkdir -p "$HOME/.local/share/applications"
    run ${pkgs.coreutils}/bin/touch "$HOME/.local/share/applications"
  '';
}
