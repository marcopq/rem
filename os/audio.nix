# Audio: PipeWire, with ALSA and PulseAudio apps on top of it.
{ ... }:

{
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
}
