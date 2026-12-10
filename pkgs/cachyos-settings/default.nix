# CachyOS's game launch wrappers, unchanged (only the shebang patched), from the flake input
# CachyOS-Settings. Used as Steam launch options:
#   dlss-swapper %command%      latest DLSS DLLs (Proton's NGX updater) + latest DLSS presets
#   dlss-swapper-dll %command%  latest DLSS presets with the game's own DLLs
# Both need proton-cachyos (os/gaming.nix).
{
  lib,
  stdenvNoCC,
  bash,
  src,
}:

stdenvNoCC.mkDerivation {
  pname = "cachyos-settings";
  version = "0-unstable-${builtins.substring 0 8 (src.lastModifiedDate or "unknown")}";
  inherit src;

  buildInputs = [ bash ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 -t $out/bin usr/bin/dlss-swapper usr/bin/dlss-swapper-dll
    runHook postInstall
  '';

  meta = {
    description = "CachyOS's DLSS launch wrappers (dlss-swapper, dlss-swapper-dll)";
    homepage = "https://github.com/CachyOS/CachyOS-Settings";
    license = lib.licenses.gpl3Only;
    platforms = lib.platforms.linux;
  };
}
