{ pkgs, ... }:

{
  programs.steam = {
    enable = true;
    extraCompatPackages = [
      pkgs.proton-cachyos-bin
    ];
  };

  environment.systemPackages = [
    pkgs.mangohud
  ];
}
