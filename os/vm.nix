# VM variant (`nixosConfigurations.<host>.config.system.build.vm`, used by `rem-vm-*`).
# Everything here lives under `virtualisation.vmVariant`, so it never affects the real host.
{
  config,
  lib,
  pkgs,
  ownPkgs,
  ...
}:

{
  virtualisation.vmVariant = {
    # Software rendering so Hyprland and GL apps start in QEMU without virgl EGL errors.
    environment.sessionVariables = {
      WLR_RENDERER_ALLOW_SOFTWARE = lib.mkDefault "1";
      WLR_NO_HARDWARE_CURSORS = lib.mkDefault "1";
      LIBGL_ALWAYS_SOFTWARE = lib.mkDefault "1";
    };

    # The VM uses an ext4 virtual disk, not the host's btrfs filesystem.
    services.btrfs.autoScrub.enable = lib.mkForce false;

    # Fallback password for interactive login; normal access uses autologin + ephemeral SSH key.
    users.users.${config.rem.user}.initialPassword = lib.mkDefault "nixos";

    # Auto-start the desktop session in the VM without stopping at the login screen.
    services.greetd.settings.initial_session = lib.mkIf config.rem.desktop.enable {
      user = config.rem.user;
      command = "${ownPkgs.omarchy}/libexec/omarchy-greetd-session";
    };

    # Ephemeral SSH key passed from the host at boot via QEMU fw_cfg (`-fw_cfg name=opt/rem-vm-ssh-key,file=...`),
    # avoiding baking keys into the Nix store.
    boot.kernelModules = [ "qemu_fw_cfg" ];

    systemd.services.rem-vm-ssh-key = {
      description = "Install ephemeral SSH key from QEMU fw_cfg";
      wantedBy = [ "multi-user.target" ];
      after = [ "systemd-modules-load.service" ];
      before = [ "sshd.service" ];
      unitConfig.ConditionPathExists = "/sys/firmware/qemu_fw_cfg/by_name/opt/rem-vm-ssh-key/raw";
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "rem-vm";
        RuntimeDirectoryMode = "0755";
      };
      script = ''
        ${pkgs.coreutils}/bin/install -m 0644 \
          /sys/firmware/qemu_fw_cfg/by_name/opt/rem-vm-ssh-key/raw \
          /run/rem-vm/authorized_keys
      '';
    };

    services.openssh = {
      enable = lib.mkForce true;
      authorizedKeysFiles = lib.mkAfter [ "/run/rem-vm/authorized_keys" ];
      settings.PermitRootLogin = lib.mkForce "prohibit-password";
    };

    virtualisation = {
      memorySize = lib.mkDefault 8192;
      cores = lib.mkDefault 4;
      diskSize = lib.mkDefault 16384;
      # Display backend is chosen at runtime by rem-vm-open (window) vs rem-vm-start (headless).
      qemu.options = [ "-vga none" ];
      forwardPorts = [
        {
          from = "host";
          host.address = "127.0.0.1";
          host.port = 2223;
          guest.port = 22;
        }
      ];
    };
  };
}
