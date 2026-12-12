# The system's management and memory: nix's settings, nh (rebuilds and cleanup), unfree packages
# and zram as swap.
{ config, lib, ... }:

{
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    auto-optimise-store = lib.mkDefault true;
  };

  # nh: friendlier nixos-rebuild (`nh os switch` shows a package diff before activating).
  # Its weekly cleanup replaces nix.gc and always keeps the last 5 generations for rollback,
  # even after weeks without rebuilding.
  programs.nh = {
    enable = true;
    flake = lib.mkDefault config.rem.paths.resolved.userConfig;
    clean = {
      enable = lib.mkDefault true;
      dates = lib.mkDefault "weekly";
      extraArgs = lib.mkDefault "--keep-since 14d --keep 5";
    };
  };

  # Its channel-based database does not work with flakes; nix-index (Home Manager) replaces it.
  programs.command-not-found.enable = lib.mkDefault false;

  # Plain: nixpkgs.config merges its values as they are, so mkDefault would not work here.
  nixpkgs.config.allowUnfree = true;

  # Swap is compressed RAM (zram), not a partition or a file.
  zramSwap.enable = lib.mkDefault true;
  # The CachyOS kernel turns zswap on; in front of zram it compresses every page twice
  # (Omarchy: etc/tmpfiles.d/omarchy-zswap.conf).
  boot.kernelParams = lib.mkIf config.zramSwap.enable [ "zswap.enabled=0" ];
}
