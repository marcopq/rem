# OpenSSH server, key-only. Each host adds its own authorized keys.
{
  lib,
  config,
  ...
}:

{
  options.rem.ssh.enable = lib.mkEnableOption "the OpenSSH server (key-only)" // {
    default = true;
  };

  config = lib.mkIf config.rem.ssh.enable {
    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "no";
      };
    };
  };
}
