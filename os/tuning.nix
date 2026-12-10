# System tuning taken from Omarchy and CachyOS: process priorities, memory, disks, network, the
# journal and how the system behaves under load or when shutting down. Works on any kernel.
{
  lib,
  config,
  pkgs,
  ...
}:

{
  options.rem.tuning.enable =
    lib.mkEnableOption "the system tuning taken from Omarchy and CachyOS"
    // {
      default = true;
    };

  config = lib.mkIf config.rem.tuning.enable {
    # Process priorities (CPU, I/O, cgroups) by program, with CachyOS's rules.
    services.ananicy = {
      enable = true;
      package = pkgs.ananicy-cpp;
      rulesProvider = pkgs.ananicy-rules-cachyos;
    };

    # /tmp in RAM (default cap: 50%), as CachyOS does on SSDs: empty after every boot and no
    # writes to the SSD. Nix builds in /nix/var/nix/builds, so large builds don't need it.
    boot.tmp.useTmpfs = lib.mkDefault true;

    # From Omarchy's etc/sysctl.d/99-omarchy-sysctl.conf.
    # Each value with mkDefault, so one can be changed without the others.
    boot.kernel.sysctl = lib.mapAttrs (_: lib.mkDefault) {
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
      SystemMaxUse = lib.mkDefault "100M";
      RuntimeMaxUse = lib.mkDefault "32M";
    };

    # Shutdown waits 5s (system) and 2s (user session) for a unit that ignores SIGTERM, not 90s
    # (Omarchy: etc/systemd/{system,user}.conf.d/10-faster-shutdown.conf).
    systemd.settings.Manager.DefaultTimeoutStopSec = lib.mkDefault "5s";
    systemd.user.settings.Manager.DefaultTimeoutStopSec = lib.mkDefault "2s";

    # A runaway app is killed before the desktop thrashes, as in Omarchy. systemd-oomd acts once
    # half of a 10s window has been spent stalled on memory, for 20s straight (Omarchy:
    # etc/systemd/oomd.conf.d/10-omarchy.conf).
    systemd.oomd.settings.OOM = {
      DefaultMemoryPressureDurationSec = lib.mkDefault "20s";
      DefaultMemoryPressureLimit = lib.mkDefault "50%";
    };
    # Only the apps started through uwsm-app (app.slice) may be killed, never the compositor
    # (Omarchy: default/systemd/user/app.slice.d/10-oomd.conf).
    systemd.user.units."app.slice" = {
      overrideStrategy = "asDropin";
      text = ''
        [Slice]
        ManagedOOMMemoryPressure=kill
        ManagedOOMSwap=kill
      '';
    };
    # Hyprland, the shell, PipeWire and the portals (session.slice) stay out of swap and get 5×
    # the CPU weight, so the desktop keeps responding under app load (Omarchy:
    # etc/systemd/user/session.slice.d/10-omarchy.conf).
    systemd.user.units."session.slice" = {
      overrideStrategy = "asDropin";
      text = ''
        [Slice]
        MemorySwapMax=0
        CPUWeight=500
      '';
    };
  };
}
