# The files the desktop rewrites itself (Omarchy's shell and commands) that rem keeps in this repo.
# They are configured from the desktop; the repo holds the copy the user last saved with
# `rem-sync save` (pkgs/rem-cli/rem-sync.sh). Each one is seeded from that copy when missing, so
# a new install starts as saved; after that the desktop's file is the user's and is never
# overwritten by a switch. `rem-sync` shows what changed since the last save and `rem-sync
# restore` puts the saved copy back. Never delete shell.json while the shell runs to get it
# seeded again: the shell falls back to Omarchy's defaults and, as soon as a widget saves a
# setting, writes them over the new seed (seen 2026-12-08). Imported by home/rem-desktop.nix.
{
  config,
  lib,
  remLib,
  ...
}:

let
  # The file under ~ = its saved copy, relative to the repo's root.
  files = {
    # Omarchy's shell: the bar, the dock, idle and the disabled plugins (see home/rem-shell.nix).
    ".config/omarchy/shell.json" = "home/rem-shell/shell.json";
  };
in
{
  home.activation.remSyncSeed = lib.hm.dag.entryAfter [ "linkGeneration" ] (
    lib.concatStrings (
      lib.mapAttrsToList (
        target: saved:
        remLib.seedFile {
          target = "${config.home.homeDirectory}/${target}";
          source = ../. + "/${saved}";
        }
      ) files
    )
  );

  # The list rem-sync reads: one "<file under ~>\t<saved copy>" line each.
  xdg.configFile."rem/sync-files".text = lib.concatLines (
    lib.mapAttrsToList (target: saved: "${target}\t${saved}") files
  );
}
