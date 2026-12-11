# Booting: systemd-boot and the kernel. The kernel is CachyOS's (latest + Clang ThinLTO + BORE +
# x86_64-v3) from nix-cachyos-kernel, downloaded prebuilt from the lantian cache instead of
# compiled (hours). Another kernel is one line: `boot.kernelPackages = pkgs.linuxPackages_latest;`.
{
  lib,
  pkgs,
  remInputs,
  ...
}:

{
  boot.loader.systemd-boot = {
    enable = lib.mkDefault true;
    # Editing the kernel cmdline at boot allows `init=/bin/sh` (root without password).
    editor = false;
    # Keep the ESP from filling up with old kernels/initrds.
    configurationLimit = lib.mkDefault 10;
  };
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  nix.settings = {
    extra-substituters = [ "https://cache.lantian.pub/lantian" ];
    extra-trusted-public-keys = [ "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ=" ];
  };

  nixpkgs.overlays = [
    remInputs.nix-cachyos-kernel.overlays.pinned
  ];

  boot.kernelPackages = lib.mkDefault pkgs.cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
}
