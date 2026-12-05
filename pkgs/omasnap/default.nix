# Omasnap, Omarchy's screenshot, annotation and OCR tool (https://github.com/omacom/omasnap,
# MIT), which upstream's omarchy-capture-screenshot runs. Ported from nixarchy's
# pkgs/apps/omasnap.nix (https://github.com/olafkfreund/nixarchy, MIT).
{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  pkg-config,
  wayland-scanner,
  wayland-protocols,
  wayland,
  libdeflate,
  qt6,
  kdePackages,
  tesseract,
  wl-clipboard,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "omasnap";
  version = "1.24.0";

  src = fetchFromGitHub {
    owner = "omacom";
    repo = "omasnap";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ntlb7Nwrg7nuvBsTsbv9Va3TOSyPLqzEimP4tGb5rAE=";
  };

  # CMakeLists names its protocol XMLs by their Arch path.
  postPatch = ''
    substituteInPlace CMakeLists.txt \
      --replace-fail /usr/share/wayland-protocols ${wayland-protocols}/share/wayland-protocols
  '';

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    wayland-scanner
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    qt6.qtbase
    # Only the layer-shell library (a KDE project, but no Plasma): the region picker and
    # the editor are layer surfaces.
    kdePackages.layer-shell-qt
    wayland
    libdeflate
  ];

  # OCR and the clipboard are run as commands, not linked.
  qtWrapperArgs = [
    "--prefix PATH : ${
      lib.makeBinPath [
        tesseract
        wl-clipboard
      ]
    }"
  ];

  meta = {
    description = "Omarchy's screenshot, annotation and OCR tool";
    homepage = "https://github.com/omacom/omasnap";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "omasnap";
  };
})
