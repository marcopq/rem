# The kernel: CachyOS's (latest + Clang ThinLTO + BORE + x86_64-v3), from nix-cachyos-kernel,
# downloaded prebuilt from the lantian cache instead of compiled (hours).
{ pkgs, inputs, ... }:

{
  nix.settings = {
    extra-substituters = [ "https://cache.lantian.pub/lantian" ];
    extra-trusted-public-keys = [ "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ=" ];
  };

  nixpkgs.overlays = [
    inputs.nix-cachyos-kernel.overlays.pinned
  ];

  boot.kernelPackages = pkgs.cachyosKernels.linuxPackages-cachyos-latest-lto-x86_64-v3;
}
