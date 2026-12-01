{ pkgs, ... }:

{
  programs.steam = {
    enable = true;
    # Proton uses Wine's native Wayland driver instead of XWayland, for every game.
    # To go back to X11 for one game: PROTON_ENABLE_WAYLAND=0 %command%
    package = pkgs.steam.override {
      extraEnv.PROTON_ENABLE_WAYLAND = "1";
    };
    extraCompatPackages = [
      pkgs.proton-cachyos-bin
    ];
  };

  environment.systemPackages = [
    pkgs.mangohud
  ];
}
