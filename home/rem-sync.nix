# The files the desktop rewrites itself (Omarchy's shell and commands) that rem keeps in this repo.
# They are configured from the desktop; the repo holds the copy the user last saved with
# `rem-sync save` (pkgs/rem-cli/rem-sync.sh). Each one is seeded from that copy when missing, so
# a new install starts as saved; after that the desktop's file is the user's and is never
# overwritten by a switch. `rem-sync` shows what changed since the last save and `rem-sync
# restore` puts the saved copy back. Never delete shell.json while the shell runs to get it
# seeded again: the shell falls back to Omarchy's defaults and, as soon as a widget saves a
# setting, writes them over the new seed (seen 2026-12-08).
#
# A file copied from Omarchy names its original (`upstream`): when an update changes it,
# rem-update runs `rem-sync upstream`, which merges Omarchy's change into the saved copy (or, for
# JSON, only shows it).
{
  config,
  lib,
  remLib,
  ...
}:

let
  # The file under ~ = its saved copy (`saved`, relative to the repo's root); for a file whose
  # reader does not watch it, the command `rem-sync restore` runs after putting it back (`reload`);
  # for one that started as Omarchy's, its path in Omarchy's source (`upstream`).
  files = {
    # Omarchy's shell: the bar, the dock, idle and the disabled plugins (see rem-shell.nix).
    ".config/omarchy/shell.json" = {
      saved = "home/rem-desktop/rem-shell/shell.json";
      upstream = "config/omarchy/shell.json";
    };
    # The shell's text size over the theme's (see rem-shell.nix).
    ".config/omarchy/shell.toml".saved = "home/rem-desktop/rem-shell/shell.toml";
    # The keyboard layout Omarchy's Hyprland config reads (default/hypr/keyboard.lua). Omarchy's
    # keyboard settings rewrite it and reload Hyprland, which reads it only then.
    ".config/omarchy/keyboard-layouts" = {
      saved = "home/rem-desktop/hyprland/keyboard-layouts";
      reload = "/run/current-system/sw/bin/hyprctl reload";
    };
    # foot's settings, which include the current theme's colours. Omarchy's font and text-size
    # commands edit it in place (omarchy-font-set, omarchy-display-text-size).
    ".config/foot/foot.ini" = {
      saved = "home/rem-desktop/foot.ini";
      upstream = "config/foot/foot.ini";
    };
  };
in
{
  config = lib.mkIf config.rem.desktop.enable {
    home.activation.remSyncSeed = lib.hm.dag.entryAfter [ "linkGeneration" ] (
      lib.concatStrings (
        lib.mapAttrsToList (
          target: file:
          remLib.seedFile {
            target = "${config.home.homeDirectory}/${target}";
            source = ../. + "/${file.saved}";
          }
        ) files
      )
    );

    # The list rem-sync reads: one "<file under ~>\t<saved>\t<reload>\t<upstream>" line each, "-"
    # for a field left out (bash's `read` would merge two tabs in a row).
    xdg.configFile."rem/sync-files".text = lib.concatLines (
      lib.mapAttrsToList (
        target: file: "${target}\t${file.saved}\t${file.reload or "-"}\t${file.upstream or "-"}"
      ) files
    );
  };
}
