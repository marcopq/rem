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
}
