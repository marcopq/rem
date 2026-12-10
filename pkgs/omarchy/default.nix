# Omarchy's Quickshell desktop shell (https://github.com/basecamp/omarchy, MIT), packaged for
# NixOS.
#
# $out/share/omarchy is the OMARCHY_PATH tree that the shell and Omarchy's Hyprland config
# (default/hypr) expect: upstream's shell/, default/, config/, applications/ and themes/, plus
# bin/ holding wrappers that put each script's runtime tools on PATH and set OMARCHY_PATH;
# the scripts themselves live in libexec/omarchy. The wrappers must be in $OMARCHY_PATH/bin
# because Omarchy's envs.lua puts that directory first on the session PATH. $out/bin links to
# them. Arch-only installers/updaters and destructive system scripts are excluded; our stub
# (./bin/omarchy-launch-versions) overrides upstream's pacman version lookup.
#
# The menu (default/omarchy/omarchy-menu.jsonc) is left empty ({}) here so the menu lives in
# ~/.config/omarchy/extensions/omarchy-menu.jsonc (installed by Home Manager), editable without root.
# The Navy session theme lives separately in pkgs/omarchy-theme for the same reason.
#
# The login screen is upstream's greetd greeter (default/splash), started by
# $out/libexec/omarchy-greetd (./greeter), which logs in to $out/libexec/omarchy-greetd-session.
#
# The Omarchy release, patches and app recipes come from nixarchy
# (https://github.com/olafkfreund/nixarchy, MIT): see pkgs/default.nix.
{
  lib,
  stdenvNoCC,
  src,
  version,
  nixarchy,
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
  ripgrep,
  xdg-terminal-exec,
  libglvnd,
  libgbm,
  # Desktop plugins & capture tools.
  curl,
  ffmpeg,
  gpu-screen-recorder,
  gum,
  hyprpicker,
  hyprsunset,
  playerctl,
  qrencode,
  tesseract,
  vips,
  wtype,
  zbar,
  # Omarchy's own apps (packaged from inputs.nixarchy in pkgs/default.nix).
  folio,
  omasnap,
  omaview,
  omarchy-speedtest,
}:

let
  # Arch-only, imperative installer/updater, destructive system setup, and Omarchy's own
  # agent/model manager scripts excluded from $OMARCHY_PATH/bin. Every other upstream script
  # (including omarchy-provision-next-boot) is packaged so enabling plugins or menu items in
  # home/ never needs an os/ edit.
  # Kept despite the exclusion above: renders a plugin's bar widget to a PNG for agents writing
  # shell plugins (the omarchy-make-plugin skill, home/agents.nix).
  keptScripts = [ "omarchy-agent-look-plugin" ];
  excludedScriptsRegex = "^(omarchy-pkg-|omarchy-install-|omarchy-remove-|omarchy-update|omarchy-upgrade-|omarchy-channel-|omarchy-migrate|omarchy-reinstall|omarchy-refresh-|omarchy-apply-|omarchy-boot-|omarchy-hibernation-|omarchy-kernel$|omarchy-snapshot$|omarchy-sudo-|omarchy-setup-security-|omarchy-setup-hostname$|omarchy-dns$|omarchy-locale-|omarchy-mise-|omarchy-provision-(first-run|hardware|owner|user)$|omarchy-system-factory-reset|omarchy-realtime-repair$|omarchy-agent|omarchy-models|omarchy-openclaw-|omarchy-games-|omarchy-dev-|omarchy-windows-vm$)";

  # nixarchy: quickshell 0.3.2's WlSessionLock::unlock() emits lockStateChanged only after
  # clearing lockTarget, leaving later lock requests stuck as a silent no-op.
  quickshellPatched =
    if quickshell.version == "0.3.2" then
      quickshell.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ "${nixarchy}/pkgs/quickshell/unlock-signal.patch" ];
      })
    else
      quickshell;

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
    quickshellPatched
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
    ripgrep # omarchy-plugin-clone renames ids in the copied files
    xdg-terminal-exec # omarchy-launch-terminal
    curl # weather
    ffmpeg # screenrecording and media helpers
    gpu-screen-recorder # screenrecording
    gum # floating presentation terminal
    hyprpicker # color picker
    hyprsunset # nightlight
    playerctl # MPRIS media service
    qrencode # Wi-Fi QR
    tesseract # OCR capture
    vips # image-picker thumbnails (vipsthumbnail)
    wtype # clipboard and emoji paste
    zbar # QR code capture (zbarimg)
    folio # omarchy-launch-files
    omasnap # omarchy-capture-screenshot
    omaview # image/media viewer
    omarchy-speedtest # network speedtest panel
  ];
in
stdenvNoCC.mkDerivation {
  pname = "omarchy";
  inherit src version;

  patches = [
    # nixarchy #1032: a critical notification its sender closes stayed on screen for good.
    "${nixarchy}/pkgs/omarchy/902-notification-sender-close.patch"
    # nixarchy #1192: a panel that fails to load logs its real error instead of a ReferenceError.
    "${nixarchy}/pkgs/omarchy/1192-panel-loader-errorstring.patch"
    # nixarchy #1663: only the newest notifications keep their text in the history; older rows keep
    # sender and time, and day-old cards no longer come back at login.
    "${nixarchy}/pkgs/omarchy/904-notification-history-text.patch"
  ];

  nativeBuildInputs = [
    makeWrapper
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

    # The preview's QML uses the bare Color singleton, which Qt 6.12's own Color type shadows
    # (docs/omarchy-shell.md, "Theme tokens"): qualify it as the shell does. With the
    # display on it starts Quickshell through Hyprland, whose PATH lacks it: give its store path.
    substituteInPlace bin/omarchy-agent-look-plugin \
      --replace-fail 'exec timeout 20 quickshell' 'exec timeout 20 ${quickshellPatched}/bin/quickshell' \
      --replace-fail 'import qs.Commons' 'import qs.Commons; import qs.Commons as Commons' \
      --replace-fail 'color: Color.background' 'color: Commons.Color.background' \
      --replace-fail '(Color.bar && Color.bar.background) ? Color.bar.background' \
      '(Commons.Color.bar && Commons.Color.bar.background) ? Commons.Color.bar.background'

    # nixarchy: omarchy-plugin-clone copies a built-in plugin out of the store with `cp -aL`,
    # which keeps the read-only mode, so the clone cannot be edited or even cleaned up.
    substituteInPlace bin/omarchy-plugin-clone \
      --replace-fail 'cp -aL ' 'cp -aL --no-preserve=mode '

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

    # Empty base menu: the menu lives in ~/.config/omarchy/extensions/omarchy-menu.jsonc
    # (home/rem-shell.nix) so edits apply without root and reload live.
    printf '{}\n' > default/omarchy/omarchy-menu.jsonc

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    share=$out/share/omarchy
    libexec=$out/libexec/omarchy
    mkdir -p $share/bin $libexec $out/bin $out/share/fonts/truetype
    cp -r shell default config applications themes icons icon.png logo.svg version $share/
    excluded_re=${lib.escapeShellArg excludedScriptsRegex}
    kept=" ${lib.concatStringsSep " " keptScripts} "
    for path in bin/*; do
      [ -f "$path" ] || continue
      script=$(basename "$path")
      if [[ $script =~ $excluded_re && $kept != *" $script "* ]]; then
        continue
      fi
      install -m755 "$path" "$libexec/"
    done
    install -m755 ${./bin}/* $libexec/
    patchShebangs --host $libexec

    # Helpers that other scripts `source` by name from PATH (omarchy-shell-config, ...) stay
    # plain links: a wrapper would exec the helper and replace the script sourcing it, which
    # then silently did nothing (omarchy-dock, omarchy-bar). The caller's wrapper sets PATH.
    sourced=" $(grep -hoE '^\s*(source|\.) omarchy-[a-z-]+' $libexec/* | awk '{print $2}' | sort -u | tr '\n' ' ')"
    for script in $libexec/*; do
      name=$(basename "$script")
      if [[ $sourced == *" $name "* ]]; then
        ln -s "$script" "$share/bin/$name"
      else
        makeWrapper "$script" "$share/bin/$name" \
          --prefix PATH : "$share/bin:${runtimePath}" \
          --set-default OMARCHY_PATH "$share" \
          --prefix GI_TYPELIB_PATH : "${glib.out}/lib/girepository-1.0"
      fi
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
      --replace-fail '@quickshell@' '${quickshellPatched}' \
      --replace-fail '@coreutils@' '${coreutils}' \
      --replace-fail '@greeterLua@' "$share/default/splash/greeter.lua"
    substitute ${./greeter/omarchy-greetd-session.sh} $out/libexec/omarchy-greetd-session \
      --replace-fail '@bash@' '${bash}' \
      --replace-fail '@uwsm@' '${uwsm}'
    chmod 755 $out/libexec/omarchy-greetd $out/libexec/omarchy-greetd-session

    # The shell's icon font.
    cp default/fonts/omarchy/omarchy.ttf $out/share/fonts/truetype/

    # Omarchy's user units, for systemd.packages (os/hyprland.nix enables them):
    # omarchy-clock-resync restarts the bar clock when the system clock jumps (resume, time or
    # zone change).
    for unit in omarchy-clock-resync.service omarchy-clock-resync.timer; do
      install -Dm644 default/systemd/user/$unit $out/lib/systemd/user/$unit
    done
    substituteInPlace $out/lib/systemd/user/omarchy-clock-resync.service \
      --replace-fail /usr/bin/omarchy-shell $share/bin/omarchy-shell

    runHook postInstall
  '';

  meta = {
    description = "Omarchy's Quickshell desktop shell, trimmed for NixOS";
    homepage = "https://github.com/basecamp/omarchy";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
