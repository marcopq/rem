{ inputs, ... }:

{
  imports = [
    inputs.konveyor.nixosModules.default
  ];

  services.desktopManager.plasma6.enable = true;
  services.displayManager.plasma-login-manager.enable = true;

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
}
