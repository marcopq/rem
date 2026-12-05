# Omarchy's Quickshell desktop shell (https://github.com/basecamp/omarchy, MIT), packaged for
# NixOS with only the parts the essential desktop needs.
#
# $out/share/omarchy is the OMARCHY_PATH tree the shell expects: upstream's shell/, default/,
# config/ and themes/, plus a curated bin/ (upstream scripts the kept plugins call, and a few
# NixOS replacements from ./bin). $out/bin holds wrappers of those scripts with their runtime
# tools on PATH and OMARCHY_PATH set, so anything the shell starts finds them too.
#
# The theme is static: Tokyo Night is rendered once here with upstream's template engine into
# $out/share/omarchy-theme/tokyo-night, which home/hyprland.nix links as the current theme.
#
# Some ideas (and the two patches in ./patches) come from nixarchy
# (https://github.com/olafkfreund/nixarchy, MIT), which packages all of Omarchy for NixOS.
{
  lib,
  stdenvNoCC,
  src,
  makeWrapper,
  bash,
  gawk,
  python3,
  nixos-artwork,
  # Runtime tools of the kept scripts and QML.
  coreutils,
  findutils,
  gnugrep,
  gnused,
  jq,
  socat,
  procps,
  util-linux,
  systemd,
  hyprland,
  quickshell,
  uwsm,
  gtk3,
  glib,
  libnotify,
  wireplumber,
  pulseaudio,
  pipewire,
  networkmanager,
  iproute2,
  iputils,
  iw,
  bluez,
  brightnessctl,
  power-profiles-daemon,
  grim,
  slurp,
  wl-clipboard,
  libxkbcommon,
  inotify-tools,
  imagemagick,
}:

let
  # Upstream scripts the kept plugins and bindings call (directly or through each other).
  upstreamScripts = [
    # Shell lifecycle and IPC
    "omarchy-launch-shell"
    "omarchy-restart-shell"
    "omarchy-shell"
    "omarchy-shell-config"
    "omarchy-menu"
    "omarchy-i18n"
    "omarchy-language"
    "omarchy-theme-bg-boot-intro"
    "omarchy-cmd-present"
    "omarchy-cmd-missing"
    "omarchy-restart-hyprctl"
    # Bar and dock
    "omarchy-bar"
    "omarchy-dock"
    "omarchy-hyprland-workspace-layout-current"
    "omarchy-hyprland-focus-app"
    "omarchy-bar-text-color"
    "omarchy-menu-keybindings"
    # Notifications and OSD
    "omarchy-notification-send"
    "omarchy-osd"
    # Audio, display brightness
    "omarchy-audio-output-volume"
    "omarchy-audio-output-sink"
    "omarchy-audio-output-set-default"
    "omarchy-audio-input-set-default"
    "omarchy-audio-sink-availability"
    "omarchy-brightness-display"
    "omarchy-hw-display"
    # Network, Bluetooth, power profiles
    "omarchy-network-status"
    "omarchy-network-wifi"
    "omarchy-network-band"
    "omarchy-network-password"
    "omarchy-bluetooth"
    "omarchy-bluetooth-power"
    "omarchy-powerprofiles-list"
    "omarchy-powerprofiles-set"
    # Lock screen
    "omarchy-hyprland-session-locked"
    "omarchy-hyprland-session-lock-stranded"
    "omarchy-system-wake"
    # Theme rendering (used at build time)
    "omarchy-theme-color"
    "omarchy-theme-set-templates"
  ];

  pythonEnv = python3.withPackages (ps: [ ps.pygobject3 ]);

  runtimePath = lib.makeBinPath [
    pythonEnv
    bash
    coreutils
    findutils
    gnugrep
    gnused
    gawk
    jq
    socat
    procps
    util-linux
    systemd
    hyprland
    quickshell
    uwsm
    gtk3 # gtk-launch, how the launcher starts apps
    glib # gdbus, gio
    libnotify
    wireplumber
    pulseaudio # pactl
    pipewire
    networkmanager
    iproute2
    iputils
    iw
    bluez
    brightnessctl
    power-profiles-daemon
    grim
    slurp
    wl-clipboard
    libxkbcommon # xkbcli
    inotify-tools # the shell watches its plugin dir
    imagemagick # bar text colour over the wallpaper
  ];

  wallpaper = "${nixos-artwork.wallpapers.nineish-dark-gray}/share/backgrounds/nixos/nix-wallpaper-nineish-dark-gray.png";
in
stdenvNoCC.mkDerivation {
  pname = "omarchy-shell";
  version = "4.6.0";
  inherit src;

  patches = [
    # nixarchy #1032: a critical notification its sender closes stayed on screen for good.
    ./patches/902-notification-sender-close.patch
    # nixarchy #1192: a panel that fails to load logs its real error instead of a ReferenceError.
    ./patches/1192-panel-loader-errorstring.patch
  ];

  nativeBuildInputs = [
    makeWrapper
    gawk
    jq
  ];
  # For patchShebangs: scripts use /bin/bash and `env python3`.
  buildInputs = [
    bash
    pythonEnv
  ];

  dontConfigure = true;

  buildPhase = ''
    runHook preBuild

    # Python helpers the shell runs by absolute path.
    substituteInPlace shell/Commons/InputMethodState.qml shell/plugins/services/idle/Service.qml \
      --replace-fail '"/usr/bin/python3"' '"${pythonEnv}/bin/python3"'

    # The trimmed menu (see the file for why).
    cp ${./omarchy-menu.jsonc} default/omarchy/omarchy-menu.jsonc

    # Render the static theme with upstream's template engine, as omarchy-theme-set would.
    patchShebangs --build bin
    export HOME=$TMPDIR/home
    next=$HOME/.local/state/omarchy/current/next-theme
    mkdir -p "$next" stubs
    cp -r themes/tokyo-night/. "$next/"
    # Glass (blur behind terminals and GTK apps) is not used here.
    printf '#!${bash}/bin/bash\nexit 0\n' > stubs/omarchy-theme-set-glass
    chmod +x stubs/omarchy-theme-set-glass
    PATH=$PWD/stubs:$PWD/bin:$PATH OMARCHY_PATH=$PWD bash bin/omarchy-theme-set-templates
    test -s "$next/shell.toml"
    mkdir -p "$next/backgrounds"
    cp ${wallpaper} "$next/backgrounds/1-nineish-dark-gray.png"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    share=$out/share/omarchy
    mkdir -p $share/bin $out/bin $out/share/omarchy-theme $out/share/fonts/truetype
    cp -r shell default config themes icons icon.png logo.svg version $share/
    for script in ${lib.escapeShellArgs upstreamScripts}; do
      install -m755 bin/$script $share/bin/
    done
    install -m755 ${./bin}/* $share/bin/
    patchShebangs --host $share/bin

    for script in $share/bin/*; do
      makeWrapper "$script" "$out/bin/$(basename "$script")" \
        --prefix PATH : "$out/bin:${runtimePath}" \
        --set-default OMARCHY_PATH "$share" \
        --prefix GI_TYPELIB_PATH : "${glib.out}/lib/girepository-1.0"
    done

    cp -r "$HOME/.local/state/omarchy/current/next-theme" $out/share/omarchy-theme/tokyo-night
    # The shell's icon font.
    cp default/fonts/omarchy/omarchy.ttf $out/share/fonts/truetype/

    runHook postInstall
  '';

  passthru.themePath = "share/omarchy-theme/tokyo-night";

  meta = {
    description = "Omarchy's Quickshell desktop shell, trimmed for NixOS";
    homepage = "https://github.com/basecamp/omarchy";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
