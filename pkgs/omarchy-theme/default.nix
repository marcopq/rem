# Static Omarchy session theme (Navy), rendered at build time with upstream's template engine.
# Kept separate from pkgs/omarchy so the home theme module never evaluates Qt, Hyprland or
# Quickshell, and theme/wallpaper edits apply via `rem-switch-home` without a password.
{
  lib,
  stdenvNoCC,
  omarchySrc,
  omarchyVersion,
  bash,
  gawk,
  jq,
}:

let
  themeName = "navy";
in
stdenvNoCC.mkDerivation {
  pname = "omarchy-theme-${themeName}";
  version = omarchyVersion;
  dontUnpack = true;
  dontConfigure = true;

  nativeBuildInputs = [
    gawk
    jq
  ];
  buildInputs = [ bash ];

  buildPhase = ''
    runHook preBuild

    mkdir -p work/default work/bin stubs
    cp -r ${omarchySrc}/default/themed work/default/themed
    cp ${omarchySrc}/bin/omarchy-theme-color ${omarchySrc}/bin/omarchy-theme-set-templates work/bin/
    chmod -R u+w work
    patchShebangs --build work/bin

    export HOME=$TMPDIR/home
    next=$HOME/.local/state/omarchy/current/next-theme
    mkdir -p "$next"
    cp -r ${./navy}/. "$next/"
    chmod -R u+w "$next"
    # Glass (blur behind terminals and GTK apps) is not used here.
    printf '#!${bash}/bin/bash\nexit 0\n' > stubs/omarchy-theme-set-glass
    chmod +x stubs/omarchy-theme-set-glass
    PATH=$PWD/stubs:$PWD/work/bin:$PATH OMARCHY_PATH=$PWD/work bash work/bin/omarchy-theme-set-templates
    test -s "$next/shell.toml"
    # navy/shell.bar.toml replaced the generated [bar] section.
    grep -qx "size-horizontal  = 32" "$next/shell.toml"

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/omarchy-theme
    cp -r "$HOME/.local/state/omarchy/current/next-theme" $out/share/omarchy-theme/${themeName}
    runHook postInstall
  '';

  passthru = {
    inherit themeName;
    themePath = "share/omarchy-theme/${themeName}";
  };

  meta = {
    description = "Rendered Navy theme for Omarchy's Quickshell desktop";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
