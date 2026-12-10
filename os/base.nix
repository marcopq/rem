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

  # /tmp in RAM (default cap: 50%), as CachyOS does on SSDs: empty after every boot and no
  # writes to the SSD. Nix builds in /nix/var/nix/builds, so large builds don't need it.
  boot.tmp.useTmpfs = true;

  zramSwap.enable = true;
  # The CachyOS kernel turns zswap on; in front of zram it compresses every page twice
  # (Omarchy: etc/tmpfiles.d/omarchy-zswap.conf).
  boot.kernelParams = [ "zswap.enabled=0" ];

  # From Omarchy's etc/sysctl.d/99-omarchy-sysctl.conf.
  boot.kernel.sysctl = {
    # Writeback in 64M/256M batches instead of 10%/20% of RAM (~3/6 GiB), which flush in
    # stalling bursts; the flusher then wakes every 15s instead of 5s.
    "vm.dirty_background_bytes" = 67108864;
    "vm.dirty_bytes" = 268435456;
    "vm.dirty_writeback_centisecs" = 1500;
    # BBR paces to the measured bandwidth instead of filling queues (bufferbloat); fq is the
    # qdisc it paces through. MTU probing fixes SSH stalls on links that drop large packets.
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr";
    "net.ipv4.tcp_mtu_probing" = 1;
    # All Magic SysRq keys (CachyOS: usr/lib/sysctl.d/70-cachyos-settings.conf), so a hung
    # desktop can still reboot cleanly with Alt+SysRq+R,E,I,S,U,B. NixOS allows only sync (16).
    "kernel.sysrq" = 1;
  };

  # Kyber holds a 2ms read latency target, so reads keep flowing while builds or updates
  # flood the disk with writes (Omarchy: etc/udev/rules.d/60-omarchy-io-scheduler.rules).
  # SSDs and NVMe only: a spinning disk never meets that target and keeps mq-deadline.
  services.udev.extraRules = ''
    ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", KERNEL=="nvme*|sd*|mmcblk*|vd*", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="kyber"
  ''
  # USB disks hold at most 16 MiB of unwritten data instead of the global 256 MiB, so a copy's
  # progress is real and ejecting finishes at once (CachyOS:
  # usr/lib/udev/rules.d/61-writeback-limits.rules).
  + ''
    ACTION=="add|change", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ENV{ID_BUS}=="usb", ATTR{bdi/strict_limit}="1", ATTR{bdi/max_bytes}="16777216"
  '';

  # Journal capped at 100 MiB on disk and 32 MiB in RAM (Omarchy, newer than 4.6.0:
  # etc/systemd/journald.conf.d/10-omarchy.conf).
  services.journald.settings.Journal = {
    SystemMaxUse = "100M";
    RuntimeMaxUse = "32M";
  };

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
