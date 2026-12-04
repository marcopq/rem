# NVIDIA proprietary driver (Wayland/KDE). Built against boot.kernelPackages (CachyOS).
{ ... }:

{
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  hardware.nvidia = {
    # Open kernel modules: recommended by NVIDIA for Turing and newer (RTX 20xx+).
    # Must be set explicitly for drivers >= 560. Not in the lantian cache: built locally (a few minutes).
    open = true;
    # Saves VRAM across suspend/resume (avoids corrupted windows after waking up).
    powerManagement.enable = true;
    # Defaults already cover: modesetting (>= 535), VA-API, kernel suspend notifiers (open + >= 595).
  };
}
