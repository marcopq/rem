{
  lib,
  config,
  pkgs,
  ownPkgs,
  ...
}:

{
  options.rem.gaming.enable = lib.mkEnableOption "Steam, Proton and the gaming tools" // {
    default = true;
  };

  config = lib.mkIf config.rem.gaming.enable {
    programs.steam = {
      enable = true;
      # Proton uses Wine's native Wayland driver instead of XWayland, for every game.
      # To go back to X11 for one game: PROTON_ENABLE_WAYLAND=0 %command%
      package = lib.mkDefault (
        pkgs.steam.override {
          extraEnv = {
            PROTON_ENABLE_WAYLAND = "1";
            # MangoHud's Vulkan layer in every game, hidden until Shift_R+F12 (home/gaming.nix).
            # OpenGL games still need `mangohud %command%`; to turn it off for one game:
            # DISABLE_MANGOHUD=1 %command%
            MANGOHUD = "1";
          };
        }
      );
      extraCompatPackages = [
        pkgs.proton-cachyos-bin
      ];
    };

    environment.systemPackages = [
      pkgs.mangohud
      # CachyOS's DLSS wrappers for one game's launch options: `dlss-swapper %command%` (latest
      # DLSS DLLs and presets) or `dlss-swapper-dll %command%` (latest presets, the game's DLLs).
      # Steam's FHS sandbox keeps the system PATH, so it finds them.
      ownPkgs.cachyos-settings
    ];

    # NT synchronization primitives in the kernel: Wine/Proton use /dev/ntsync when it exists
    # (faster than fsync/esync in CPU-bound games) and fall back otherwise.
    boot.kernelModules = [ "ntsync" ];
  };
}
