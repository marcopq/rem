# User settings for the games and tools installed by os/gaming.nix.
{
  config,
  lib,
  osConfig,
  ...
}:

{
  options.rem.gaming.enable = lib.mkOption {
    type = lib.types.bool;
    default = osConfig.rem.gaming.enable;
    defaultText = lib.literalExpression "osConfig.rem.gaming.enable";
    description = "Whether to set up the gaming tools' user side. Follows the system's switch.";
  };

  config = lib.mkIf config.rem.gaming.enable {
    # MangoHud starts hidden; Shift_R+F12 shows it. The default stats (fps, frametime,
    # CPU/GPU load) stay on, vram adds the VRAM in use.
    xdg.configFile."MangoHud/MangoHud.conf".text = ''
      vram
      no_display
      toggle_hud=Shift_R+F12
    '';
  };
}
