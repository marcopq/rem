# Your own system settings, on every machine: your account, git identity, language, time zone and
# keyboard, and where this repo lives.
{ pkgs, ... }:

{
  # The user the distro's modules refer to (the login screen, policies).
  rem.user = "alice";

  users.users.alice = {
    isNormalUser = true;
    shell = pkgs.fish;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
  };

  programs.git.config.user = {
    name = "Alice";
    email = "alice@example.com";
  };

  time.timeZone = "Europe/Madrid";
  i18n.defaultLocale = "en_US.UTF-8";
  console.keyMap = "us";
  # The keyboard of the login screen and, at first, of the desktop (its own layouts are then set
  # from the desktop).
  services.xserver.xkb.layout = "us";

  # This repo: rem-build, rem-switch and nh build from here.
  programs.nh.flake = "/home/alice/nixos-config";
}
