{ inputs, ... }:

{
  imports = [
    inputs.konveyor.nixosModules.default
  ];

  services.desktopManager.plasma6.enable = true;
  services.displayManager.plasma-login-manager.enable = true;

  # Plasma reloads its app menu when an applications dir gets a newer mtime. Nix store dirs keep a
  # fixed mtime, so apps installed by a switch only showed up after restarting plasmashell.
  # Touching a real applications dir makes it reload (and see the Nix apps) next time it is opened.
  system.userActivationScripts.plasmaAppMenu = ''
    mkdir -p "$HOME/.local/share/applications"
    touch "$HOME/.local/share/applications"
  '';

  services.xserver.xkb = {
    layout = "es";
    variant = "";
  };

  # Run Chromium/Electron apps natively on Wayland
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  # Konveyor: only the KWin tiling effect + System Settings page + CLI (no Kontrol Panel / widgets / services).
  programs.konveyor = {
    enable = true;
    enableWidgets = false;
  };

  # KDE reads /etc/xdg as system-wide defaults, below the user's ~/.config.
  # Settings changed in System Settings are saved to ~/.config and survive rebuilds;
  # these values only apply where the user has not chosen anything.
  # Power (AC): dim the screen after 15 min, turn it off after 30 (1 min when locked), never suspend.
  environment.etc."xdg/powerdevilrc".text = ''
    [AC][Display]
    DimDisplayWhenIdle=true
    DimDisplayIdleTimeoutSec=900
    TurnOffDisplayIdleTimeoutSec=1800
    TurnOffDisplayIdleTimeoutWhenLockedSec=60

    [AC][SuspendAndShutdown]
    AutoSuspendAction=0
  '';

  # Screen locker: no automatic locking, no lock on resume.
  environment.etc."xdg/kscreenlockerrc".text = ''
    [Daemon]
    Autolock=false
    Timeout=0
    LockOnResume=false
  '';

  # Mouse side buttons switch tabs (KWin rebinds them to Ctrl+PgDown / Ctrl+PgUp).
  environment.etc."xdg/kcminputrc".text = ''
    [ButtonRebinds][Mouse]
    ExtraButton1=Key,Ctrl+PgDown
    ExtraButton2=Key,Ctrl+PgUp
  '';

  # Start every login with an empty session. On Wayland, restored windows lose
  # their monitor and land wherever the cursor is.
  environment.etc."xdg/ksmserverrc".text = ''
    [General]
    loginMode=emptySession
  '';
}
