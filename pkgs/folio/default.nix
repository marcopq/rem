# Folio, Omarchy's Qt 6 file manager (https://github.com/omacom/folio, MIT); not nixpkgs'
# `folio`, which is a GNOME notes app. Ported from nixarchy's pkgs/apps/folio.nix
# (https://github.com/olafkfreund/nixarchy, MIT).
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  qt6,
  pkg-config,
  glib,
  zlib,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "folio";
  version = "0.8.3";

  src = fetchFromGitHub {
    owner = "omacom";
    repo = "folio";
    tag = "v${finalAttrs.version}";
    hash = "sha256-s9ghYddaLW2X5dt4YO2q1OqFlP2zkAeXDSbTLrvnjqw=";
  };

  nativeBuildInputs = [
    cmake
    qt6.wrapQtAppsHook
    pkg-config
  ];

  # Qt6 Core/Gui/Qml/Quick/QuickControls2/DBus/Concurrent, gio and zlib; imageformats,
  # multimedia and wayland are runtime plugins (previews).
  buildInputs = [
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtimageformats
    qt6.qtmultimedia
    qt6.qtwayland
    glib
    zlib
  ];

  # Its plugin path is compiled in from CMAKE_INSTALL_FULL_DATADIR.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test -d "$out/share/folio/plugins"
    runHook postInstallCheck
  '';

  meta = {
    description = "Omarchy's keyboard-first file manager";
    homepage = "https://github.com/omacom/folio";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "folio";
  };
})
