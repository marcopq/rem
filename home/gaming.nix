# User settings for the games and tools installed by os/gaming.nix.
{
  # MangoHud starts hidden; Shift_R+F12 shows it. The default stats (fps, frametime,
  # CPU/GPU load) stay on, vram adds the VRAM in use.
  xdg.configFile."MangoHud/MangoHud.conf".text = ''
    vram
    no_display
    toggle_hud=Shift_R+F12
  '';
}
