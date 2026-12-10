# Key remapping below the desktop (works in any session and on the console).
{
  services.keyd = {
    enable = true;
    keyboards.default = {
      # Every keyboard except the MX Master mouse, which also announces itself as a keyboard
      # (its side buttons keep their default Back/Forward).
      ids = [
        "*"
        "-046d:4082"
      ];
      settings = {
        # Caps Lock held for longer than this and released alone sends nothing (no stray Esc).
        global.overload_tap_timeout = 200;
        main = {
          # Tap: Esc. Held with another key: Super.
          capslock = "overload(meta, esc)";
          # The ç key types "/" (Shift+7 on the Spanish layout)...
          backslash = "S-7";
          # keyd turns both Shift keys into its shift layer, which it always sends as the left
          # Shift. Pass the right one through, so shortcuts that need it (MangoHud's
          # Shift_R+F12) see it.
          rightshift = "rightshift";
        };
        # ...and AltGr+ç still types "}".
        altgr.backslash = "G-backslash";
      };
    };
  };

  # keyd exits with the signal number on SIGTERM (signal(SIGTERM, exit) in keyd.c), so a
  # normal stop (every shutdown) was reported as a failure. Real crashes still are.
  systemd.services.keyd.serviceConfig.SuccessExitStatus = 15;
}
