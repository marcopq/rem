# NVIDIA proprietary driver (Wayland, Hyprland). Built against boot.kernelPackages (CachyOS).
{
  lib,
  config,
  ...
}:

{
  options.rem.nvidia.enable = lib.mkEnableOption "the NVIDIA proprietary driver";

  config = lib.mkIf config.rem.nvidia.enable {
    services.xserver.videoDrivers = [ "nvidia" ];

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    hardware.nvidia = {
      # Open kernel modules: recommended by NVIDIA for Turing and newer (RTX 20xx+).
      # Must be set explicitly for drivers >= 560. Not in the lantian cache: built locally (a few minutes).
      open = lib.mkDefault true;
      # Saves VRAM across suspend/resume (avoids corrupted windows after waking up).
      powerManagement.enable = lib.mkDefault true;
      # Defaults already cover: modesetting (>= 535), VA-API, kernel suspend notifiers (open + >= 595).
    };

    # Shader disk cache up to 4 GiB (default 1 GiB) for every app, so games and browsers don't
    # evict shaders and stutter recompiling them. Read at login.
    environment.sessionVariables.__GL_SHADER_DISK_CACHE_SIZE = lib.mkDefault "4294967296";
  };
}
