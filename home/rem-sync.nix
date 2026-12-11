# The files the desktop rewrites itself (Omarchy's shell and commands) that rem ships a default for
# and the user may keep their own copy of. rem's defaults are in ./config and the user's copies in
# their repo's user/config (rem.sync.userConfig), both laid out like ~/.config, as Omarchy's own
# config/ is. Every file found there is handled; no list to keep.
#
# Each file is seeded from the user's copy, else rem's default, when missing, so a new install
# starts as saved; after that the desktop's file is the user's and is never overwritten by a
# switch. rem-sync-diff shows what changed on the desktop since the last save, rem-sync-save copies
# it into user/config and rem-sync-restore puts the saved copy back (pkgs/rem-cli/rem-sync.sh).
# Never delete shell.json while the shell runs to get it seeded again: the shell falls back to
# Omarchy's defaults and, as soon as a widget saves a setting, writes them over the new seed (seen
# 2026-12-08).
#
# Omarchy's changes to a file that started as its own (the same path under Omarchy's config/) reach
# rem's default through rem's scripts/bump-upstream.sh; rem-update shows the user what rem's
# defaults changed for the files they keep own copies of.
{
  config,
  lib,
  remLib,
  ...
}:

let
  cfg = config.rem.sync;
  # The files under a folder, by their path inside it. Each is copied to the store on its own, so
  # its path changes only with its content, not with every commit of the repo holding it.
  filesIn =
    dir:
    lib.optionalAttrs (dir != null && builtins.pathExists dir) (
      lib.listToAttrs (
        map (
          path:
          lib.nameValuePair
            (builtins.unsafeDiscardStringContext (lib.removePrefix "${toString dir}/" (toString path)))
            (
              builtins.path {
                inherit path;
                # Only the store copy's name: characters a store path can't hold (a space, @) become
                # "-"; the file keeps its own name under ~/.config.
                name = lib.strings.sanitizeDerivationName (baseNameOf path);
              }
            )
        ) (lib.filesystem.listFilesRecursive dir)
      )
    );
  defaults = filesIn ./config;
in
{
  options.rem.sync = {
    userConfig = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        The user's own copies of the desktop's files: their repo's user/config, laid out like
        ~/.config. rem.lib.mkFlake sets it when the folder exists.
      '';
    };
    files = lib.mkOption {
      type = lib.types.attrsOf lib.types.path;
      readOnly = true;
      description = ''
        Each file rem-sync handles, by its path under ~/.config: the copy it is seeded from (the
        user's, else rem's default).
      '';
    };
  };

  config = lib.mkMerge [
    { rem.sync.files = defaults // filesIn cfg.userConfig; }

    (lib.mkIf config.rem.desktop.enable {
      home.activation.remSyncSeed = lib.hm.dag.entryAfter [ "linkGeneration" ] (
        lib.concatStrings (
          lib.mapAttrsToList (
            rel: source:
            remLib.seedFile {
              target = "${config.xdg.configHome}/${rel}";
              inherit source;
            }
          ) cfg.files
        )
      );

      # The list rem-sync reads: one "<path under ~/.config>\t<rem's default>" line each, "-" when
      # rem ships none. The user's copy is always user/config/<path> in their repo.
      xdg.configFile."rem/sync-files".text = lib.concatLines (
        lib.mapAttrsToList (
          rel: _: "${rel}\t${if defaults ? ${rel} then "${defaults.${rel}}" else "-"}"
        ) cfg.files
      );
    })
  ];
}
