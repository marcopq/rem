# Omarchy's Quickshell desktop shell (https://github.com/basecamp/omarchy, MIT), packaged for
# NixOS with only the parts the essential desktop needs.
#
# $out/share/omarchy is the OMARCHY_PATH tree that the shell and Omarchy's Hyprland config
# (default/hypr) expect: upstream's shell/, default/, config/, applications/ and themes/, plus a
# curated bin/ of upstream scripts (those the kept plugins, the core bindings and the autostart
# call). bin/ holds wrappers that put each script's runtime tools on PATH and set OMARCHY_PATH;
# the scripts themselves live in libexec/omarchy. The wrappers must be in $OMARCHY_PATH/bin
# because Omarchy's envs.lua puts that directory first on the session PATH. $out/bin links to
# them. The one stub left (./bin) is omarchy-launch-versions, which asks pacman for versions.
#
# The login screen is upstream's greetd greeter (default/splash), started by
# $out/libexec/omarchy-greetd (./greeter), which logs in to $out/libexec/omarchy-greetd-session.
#
# The theme is static: our own Navy (./themes/navy: colours and wallpaper) is rendered once here
# with upstream's template engine into $out/share/omarchy-theme/navy (passthru.themePath), which
# home/hyprland.nix links as the current theme. Its login screen colours go to
# $out/share/omarchy-theme/navy.login-colors (passthru.greeterColorsPath), for os/hyprland.nix.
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
  dejavu_fonts,
  # Runtime tools of the kept scripts and QML.
  coreutils,
  findutils,
  gnugrep,
  gnused,
  jq,
  socat,
  procps,
  util-linux,
  udisks,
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
  xdg-terminal-exec,
  libglvnd,
  libgbm,
  # Omarchy's own apps (pkgs/folio, pkgs/omasnap).
  folio,
  omasnap,
}:

let
  # Upstream scripts the kept plugins, bindings and autostart call (directly or through each
  # other). Anything else Omarchy's Hyprland config binds is not packaged and does nothing.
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
    "omarchy-tray-context-menu" # tray apps without a D-Bus menu
    # Notifications and OSD
    "omarchy-notification-send"
    "omarchy-notification-wait"
    "omarchy-osd"
    # Audio, display and keyboard brightness
    "omarchy-audio-output-volume"
    "omarchy-audio-output-sink"
    "omarchy-audio-output-set-default"
    "omarchy-audio-input-set-default"
    "omarchy-audio-sink-availability"
    "omarchy-brightness-display"
    "omarchy-brightness-keyboard"
    "omarchy-hw-display"
    "omarchy-hyprland-monitor-focused" # which monitor the brightness keys act on
    # Mic mute and output switch keys
    "omarchy-audio-input-mute"
    "omarchy-brightness-keyboard-mute"
    "omarchy-audio-output-switch"
    # Monitor scaling bindings (Super+/, Super+Alt+/)
    "omarchy-hyprland-monitor-scaling"
    "omarchy-hyprland-monitor-layout"
    "omarchy-hyprland-monitor-persist"
    # Display panel in the bar (omarchy.monitor)
    "omarchy-monitor-state"
    "omarchy-hyprland-monitor-resolution"
    "omarchy-hyprland-monitor-rotate"
    "omarchy-display-text-size"
    # Network, Bluetooth, power profiles
    "omarchy-network-status"
    "omarchy-network-wifi"
    "omarchy-network-band"
    "omarchy-network-password"
    "omarchy-bluetooth"
    "omarchy-bluetooth-power"
    "omarchy-powerprofiles-list"
    "omarchy-powerprofiles-set"
    "omarchy-powerprofiles-init"
    # Apps: terminal (foot through xdg-terminal-exec), files (Folio), browser, screenshots
    # (Omasnap)
    "omarchy-launch-terminal"
    "omarchy-cmd-terminal-cwd"
    "omarchy-launch-files"
    "omarchy-launch-files-cwd"
    "omarchy-launch-tui" # terminal apps from the launcher
    "omarchy-launch-browser"
    "omarchy-cmd-default-browser"
    "omarchy-cmd-browser-handoff"
    "omarchy-capture-screenshot"
    # Lock screen and session
    "omarchy-system-lock"
    "omarchy-system"
    "omarchy-system-wake"
    "omarchy-state"
    "omarchy-hook"
    "omarchy-hyprland-session-locked"
    "omarchy-hyprland-session-lock-stranded"
    # Window management bindings
    "omarchy-hyprland-window-close-all"
    "omarchy-hyprland-window-pop"
    "omarchy-hyprland-window-tile"
    "omarchy-hyprland-window-width"
    "omarchy-hyprland-window-minimize"
    "omarchy-hyprland-window-tiled-fullscreen-toggle"
    "omarchy-hyprland-workspace-layout-toggle"
    "omarchy-hyprland-workspace-layout-default"
    "omarchy-hyprland-window-gaps-toggle"
    "omarchy-hyprland-window-transparency-toggle"
    "omarchy-hyprland-window-single-square-aspect-toggle"
    # Toggle bindings: top bar, full-screen desktop, locking on idle
    "omarchy-toggle"
    "omarchy-toggle-bar"
    "omarchy-toggle-fullscreen-desktop"
    "omarchy-toggle-idle"
    # Started at login through uwsm-app, which reports a missing command as an app failure:
    # removable drives (udisks2) and monitor hotplug / laptop lid handling.
    "omarchy-drive-automount"
    "omarchy-drive-unlock"
    "omarchy-hyprland-monitor-watch"
    "omarchy-hyprland-monitor-clamshell"
    "omarchy-hyprland-monitor-external-active"
    "omarchy-hyprland-monitor-identity"
    "omarchy-hyprland-monitor-internal"
    "omarchy-hyprland-monitor-internal-mirror"
    "omarchy-hyprland-monitor-laptop"
    "omarchy-hyprland-monitor-modeless"
    "omarchy-hyprland-reload-guard"
    "omarchy-hyprland-toggle"
    "omarchy-hyprland-toggle-disabled"
    "omarchy-hw-clamshell"
    "omarchy-hw-external-monitors"
    "omarchy-hw-laptop"
    "omarchy-hw-laptop-closed"
    "omarchy-system-lid-inhibit"
    "omarchy-provision-next-boot"
    # Lighter look when Hyprland renders on the CPU (VMs)
    "omarchy-hyprland-software-rendering"
    "omarchy-hw-software-rendering"
    "omarchy-toggle-enabled"
    "omarchy-hyprland-toggle-enabled"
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
    util-linux # setsid, logger, flock, lsblk
    udisks # udisksctl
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
    xdg-terminal-exec # omarchy-launch-terminal
    folio # omarchy-launch-files
    omasnap # omarchy-capture-screenshot
  ];

  themeName = "navy";
in
stdenvNoCC.mkDerivation {
  pname = "omarchy";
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
  # For patchShebangs: scripts use /bin/bash, /usr/bin/python3 and `env python3`.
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

    # omarchy-hw-software-rendering loads EGL and GBM with ctypes by soname, which finds
    # nothing outside an FHS system.
    substituteInPlace bin/omarchy-hw-software-rendering \
      --replace-fail '"libEGL.so.1"' '"${libglvnd}/lib/libEGL.so.1"' \
      --replace-fail '"libGLESv2.so.2"' '"${libglvnd}/lib/libGLESv2.so.2"' \
      --replace-fail '"libgbm.so.1"' '"${libgbm}/lib/libgbm.so.1"'
    substituteInPlace bin/omarchy-hyprland-reload-guard \
      --replace-fail '/usr/bin/hyprctl' '${hyprland}/bin/hyprctl'

    # The login screen (default/splash: greeter.lua and ui/greeter.qml with the QML it loads),
    # started by greetd through $out/libexec/omarchy-greetd instead of upstream's
    # default/splash/greeter. Ported from nixarchy (github olafkfreund/nixarchy, MIT): the
    # session, colours file and font come from the launcher and the store, not /usr or /var.
    substituteInPlace default/splash/greeter.lua \
      --replace-fail '/usr/share/omarchy/default/splash/ui/greeter.qml' \
      "$out/share/omarchy/default/splash/ui/greeter.qml"
    substituteInPlace default/splash/ui/greeter.qml \
      --replace-fail 'readonly property var session: ["/usr/share/omarchy/default/splash/login-session"]' \
      'readonly property var session: [Quickshell.env("OMARCHY_GREETER_SESSION") ?? ""]' \
      --replace-fail 'path: "/var/lib/omarchy/login/colors"' \
      'path: Quickshell.env("OMARCHY_GREETER_COLORS") ?? ""'
    substituteInPlace default/splash/ui/Splash.qml \
      --replace-fail 'file:///usr/share/fonts/noto/NotoSansMono-Regular.ttf' \
      'file://${dejavu_fonts}/share/fonts/truetype/DejaVuSansMono.ttf'

    # The trimmed menu (see the file for why).
    cp ${./omarchy-menu.jsonc} default/omarchy/omarchy-menu.jsonc

    # Render the static theme with upstream's template engine, as omarchy-theme-set would.
    patchShebangs --build bin
    export HOME=$TMPDIR/home
    next=$HOME/.local/state/omarchy/current/next-theme
    mkdir -p "$next" stubs
    cp -r ${./themes/navy}/. "$next/"
    chmod -R u+w "$next"
    # Glass (blur behind terminals and GTK apps) is not used here.
    printf '#!${bash}/bin/bash\nexit 0\n' > stubs/omarchy-theme-set-glass
    chmod +x stubs/omarchy-theme-set-glass
    PATH=$PWD/stubs:$PWD/bin:$PATH OMARCHY_PATH=$PWD bash bin/omarchy-theme-set-templates
    test -s "$next/shell.toml"

    # The login screen's colours, as omarchy-theme-set-splash writes them to
    # /var/lib/omarchy/login/colors (read by default/splash/ui/SplashColors.qml).
    color() { OMARCHY_PATH=$PWD bash bin/omarchy-theme-color --file "$next/colors.toml" "$@"; }
    {
      echo "background=$(color splash_background background)"
      echo "foreground=$(color splash_foreground foreground)"
      echo "accent=$(color splash_accent accent)"
      echo "error=$(color splash_error red)"
    } >login-colors

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    share=$out/share/omarchy
    libexec=$out/libexec/omarchy
    mkdir -p $share/bin $libexec $out/bin $out/share/omarchy-theme $out/share/fonts/truetype
    cp -r shell default config applications themes icons icon.png logo.svg version $share/
    for script in ${lib.escapeShellArgs upstreamScripts}; do
      install -m755 bin/$script $libexec/
    done
    install -m755 ${./bin}/* $libexec/
    patchShebangs --host $libexec

    for script in $libexec/*; do
      name=$(basename "$script")
      makeWrapper "$script" "$share/bin/$name" \
        --prefix PATH : "$share/bin:${runtimePath}" \
        --set-default OMARCHY_PATH "$share" \
        --prefix GI_TYPELIB_PATH : "${glib.out}/lib/girepository-1.0"
      ln -s "$share/bin/$name" "$out/bin/$name"
    done

    # Omarchy's terminal preference for xdg-terminal-exec (foot) when XDG_CURRENT_DESKTOP is
    # Hyprland, found through XDG_DATA_DIRS.
    install -Dm644 default/xdg-terminal-exec/hyprland-xdg-terminals.list \
      $out/share/xdg-terminal-exec/hyprland-xdg-terminals.list

    # Omarchy's Terminal and Browser launchers (the dock pins them; they open the default
    # terminal and browser) with their icons.
    for app in omarchy-terminal omarchy-browser; do
      install -Dm644 applications/$app.desktop $out/share/applications/$app.desktop
      install -Dm644 applications/icons/$app.png $out/share/icons/hicolor/512x512/apps/$app.png
    done

    # The greetd launcher (with the Hyprland and Quickshell the session uses) and the session it
    # starts. Not wrapped like the scripts above: greetd runs them with their own environment.
    substitute ${./greeter/omarchy-greetd.sh} $out/libexec/omarchy-greetd \
      --replace-fail '@bash@' '${bash}' \
      --replace-fail '@hyprland@' '${hyprland}' \
      --replace-fail '@quickshell@' '${quickshell}' \
      --replace-fail '@coreutils@' '${coreutils}' \
      --replace-fail '@greeterLua@' "$share/default/splash/greeter.lua"
    substitute ${./greeter/omarchy-greetd-session.sh} $out/libexec/omarchy-greetd-session \
      --replace-fail '@bash@' '${bash}' \
      --replace-fail '@uwsm@' '${uwsm}'
    chmod 755 $out/libexec/omarchy-greetd $out/libexec/omarchy-greetd-session

    cp -r "$HOME/.local/state/omarchy/current/next-theme" $out/share/omarchy-theme/${themeName}
    install -m644 login-colors $out/share/omarchy-theme/${themeName}.login-colors
    # The shell's icon font.
    cp default/fonts/omarchy/omarchy.ttf $out/share/fonts/truetype/

    runHook postInstall
  '';

  passthru = {
    inherit themeName;
    themePath = "share/omarchy-theme/${themeName}";
    greeterColorsPath = "share/omarchy-theme/${themeName}.login-colors";
  };

  meta = {
    description = "Omarchy's Quickshell desktop shell, trimmed for NixOS";
    homepage = "https://github.com/basecamp/omarchy";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
