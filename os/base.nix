# Shared by every host: boot, locale, nix, audio, user marco, git.
# No credentials or machine-specific access here (those live in hosts/<name>).
{
  lib,
  pkgs,
  ...
}:

{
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
  # The CachyOS kernel turns zswap on; in front of zram it compresses every page twice
  # (Omarchy: etc/tmpfiles.d/omarchy-zswap.conf).
  boot.kernelParams = [ "zswap.enabled=0" ];

  # Audio via PipeWire
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
    # Keep Bluetooth headphones on A2DP: games opening a mic (e.g. Halo voice chat)
    # would otherwise switch them to the low-quality HSP/HFP headset profile.
    # The headset profile can still be picked by hand in the desktop's audio settings.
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

  # git in /etc/gitconfig, with the GitHub CLI as credential helper (`gh auth login` once, then
  # `git push` works).
  programs.git = {
    enable = true;
    config = {
      # GitHub noreply address, so commits made on any machine are attributed without exposing an email.
      user = {
        name = "marcopq";
        email = "74911221+marcopq@users.noreply.github.com";
      };
      # The empty helper drops any helper set before this one.
      credential = lib.genAttrs [ "https://github.com" "https://gist.github.com" ] (_: {
        helper = [
          ""
          "${lib.getExe pkgs.gh} auth git-credential"
        ];
      });
    };
  };

  environment.systemPackages = with pkgs; [
    gh
    vim
    curl
    wget
    ripgrep
    fd
    jq
    btop
  ];
}
