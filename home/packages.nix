# The packages the user installs from the desktop without a password (rem-pkg-add, rem-pkg-drop):
# JSON lists of nixpkgs attribute names (`hello`, `kdePackages.kate`) in the user's repo,
# user/packages.json for every machine and hosts/<host>/packages.json for one, which
# rem.lib.mkFlake passes here. A name that is not a package fails the switch, every bad name at
# once (assertions); a package nixpkgs removed fails with nixpkgs' own message, which names its
# replacement.
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.rem.packages;
  isNames = names: builtins.isList names && lib.all builtins.isString names;
  lists = map (file: {
    inherit file;
    names = lib.importJSON file;
  }) cfg.lists;
  entries = lib.concatMap (
    list:
    map (name: {
      inherit (list) file;
      inherit name;
      # null when no attribute has that name; a set of packages (kdePackages) is not a package.
      value = lib.attrByPath (lib.splitString "." name) null pkgs;
    }) (if isNames list.names then list.names else [ ])
  ) lists;
in
{
  options.rem.packages.lists = lib.mkOption {
    type = lib.types.listOf lib.types.path;
    default = [ ];
    description = ''
      JSON files, each a list of nixpkgs attribute names to install for the user. rem.lib.mkFlake
      sets the user's repo's user/packages.json and hosts/<host>/packages.json when they exist.
    '';
  };

  config = {
    assertions =
      map (list: {
        assertion = isNames list.names;
        # toString: the path ending in user/… or hosts/…, not a copy of the file in the store.
        message = "rem: ${toString list.file} must be a JSON list of package names.";
      }) lists
      ++ map (entry: {
        assertion = lib.isDerivation entry.value;
        message = "rem: '${entry.name}' in ${toString entry.file} is not a package in nixpkgs.";
      }) entries;

    # Only the packages: a bad name would fail home.packages' type check before the assertions.
    home.packages = map (entry: entry.value) (lib.filter (entry: lib.isDerivation entry.value) entries);
  };
}
