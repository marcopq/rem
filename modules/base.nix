# Shared by every host: boot, locale, nix, audio, user marco and Home Manager.
# No credentials or machine-specific access here (those live in hosts/<name>).
{
  lib,
  pkgs,
  inputs,
  ...
}:

{
  imports = [
    inputs.home-manager.nixosModules.home-manager
  ];

  boot.loader.systemd-boot = {
    enable = true;
    # Editing the kernel cmdline at boot allows `init=/bin/sh` (root without password).
    editor = false;
    # Keep the ESP from filling up with old kernels/initrds.
    configurationLimit = 10;
  };
  boot.loader.efi.canTouchEfiVariables = lib.mkDefault true;

  networking.networkmanager.enable = true;
  networking.firewall.enable = true;

  time.timeZone = "America/Santiago";
  i18n.defaultLocale = "es_CL.UTF-8";
  console.keyMap = "es";

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    auto-optimise-store = true;
  };

  # nh: friendlier nixos-rebuild (`nh os switch` shows a package diff before activating).
  # Its weekly cleanup replaces nix.gc and always keeps the last 5 generations for rollback,
  # even after weeks without rebuilding.
  programs.nh = {
    enable = true;
    flake = "/home/marco/nixos-config";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 14d --keep 5";
    };
  };

  # Its channel-based database does not work with flakes; nix-index (Home Manager) replaces it.
  programs.command-not-found.enable = false;

  nixpkgs.config.allowUnfree = true;

  zramSwap.enable = true;

  # Audio via PipeWire
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # Keep Bluetooth headphones on A2DP: games opening a mic (e.g. Halo voice chat)
    # would otherwise switch them to the low-quality HSP/HFP headset profile.
    # The headset profile can still be picked by hand in Plasma's audio settings.
    wireplumber.extraConfig."51-bluetooth-no-autoswitch" = {
      "wireplumber.settings" = {
        "bluetooth.autoswitch-to-headset-profile" = false;
      };
    };
  };

  programs.fish.enable = true;

  users.users.marco = {
    isNormalUser = true;
    # Fixed uid so files on the shared data disks (owned by uid 1000) stay owned by marco.
    uid = 1000;
    shell = pkgs.fish;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
  };

  environment.systemPackages = with pkgs; [
    git
    vim
    curl
    wget
    ripgrep
    fd
    jq
    btop
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    backupFileExtension = "hm-backup";
    extraSpecialArgs = { inherit inputs; };
    users.marco = import ../home;
  };
}
