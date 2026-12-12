# rem.lib.mkFlake: the outputs of a user's repo, built from its folders (rem's ARCHITECTURE.md).
# Every directory in hosts/ is a machine, named after it: its system is rem's modules +
# user/os.nix + hosts/<host>/, its Home Manager config (`<user>@<host>`) rem's home modules +
# user/home.nix + hosts/<host>/home.nix. user/config/ holds the user's own copies of the desktop's
# files (rem-config-sync), user/packages.json the packages they install from the desktop
# (rem-pkg-add; hosts/<host>/packages.json for one machine only). Adding a machine is adding its
# folder (and `git add`-ing it: a flake only sees tracked files); the user's flake.nix never
# changes.
remInputs:
{
  # The user's flake inputs; `inputs.self` is their repo. Their hosts and user/ modules get them
  # as the `inputs` module argument (rem's own are `remInputs`).
  inputs,
  # The user's repo (the template's check passes a folder).
  root ? inputs.self,
}:

let
  inherit (remInputs) self nixpkgs home-manager;
  inherit (nixpkgs) lib;
  system = "x86_64-linux";
  pkgs = nixpkgs.legacyPackages.${system};

  # Directories only: a stray file under hosts/ (a README, an editor's backup) is not a machine.
  hosts = lib.attrNames (
    lib.filterAttrs (_: kind: kind == "directory") (builtins.readDir (root + "/hosts"))
  );
  userConfig = root + "/user/config";

  homeModules =
    hostName:
    [
      self.homeModules.default
      (root + "/user/home.nix")
      (root + "/hosts/${hostName}/home.nix")
    ]
    ++ lib.optional (builtins.pathExists userConfig) { rem.config.userConfig = userConfig; }
    ++ [
      # The packages the user installs from the desktop (rem-pkg-add), for every machine and for
      # this one.
      {
        rem.packages.lists = lib.filter builtins.pathExists [
          (root + "/user/packages.json")
          (root + "/hosts/${hostName}/packages.json")
        ];
      }
    ];

  # The output name equals the hostname, so `nh os switch` selects it automatically.
  mkHost =
    hostName:
    lib.nixosSystem {
      specialArgs = { inherit inputs; };
      modules = [
        self.nixosModules.default
        (root + "/user/os.nix")
        (root + "/hosts/${hostName}")
        {
          networking.hostName = hostName;
          # Include the user's Home Manager config inside the VM (on the real host Home Manager
          # runs standalone via rem-switch-home).
          virtualisation.vmVariant =
            { config, ... }:
            {
              imports = [ home-manager.nixosModules.home-manager ];
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = { inherit inputs; };
                users.${config.rem.user}.imports = homeModules hostName;
              };
            };
        }
      ];
    };

  # Standalone Home Manager (`rem-switch-home`, no root): only what should update without a
  # password. It gets the host's system config as `osConfig`, so home/ follows the system's
  # switches (rem.<module>.enable) as when Home Manager runs inside NixOS.
  mkHome =
    hostName:
    home-manager.lib.homeManagerConfiguration {
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      extraSpecialArgs = {
        inherit inputs;
        osConfig = nixosConfigurations.${hostName}.config;
      };
      modules = homeModules hostName;
    };

  nixosConfigurations = lib.genAttrs hosts mkHost;

  # Named user@hostname, so `nh home switch` selects it automatically.
  homeConfigurations = lib.listToAttrs (
    map (
      hostName:
      lib.nameValuePair "${nixosConfigurations.${hostName}.config.rem.user}@${hostName}" (mkHome hostName)
    ) hosts
  );
in
{
  inherit nixosConfigurations homeConfigurations;

  # `nix fmt` formats every .nix file in the repo with the official formatter (nixfmt via treefmt).
  formatter.${system} = pkgs.nixfmt-tree;

  checks.${system} = {
    # `nix flake check` fails if any .nix file is not formatted (besides evaluating every host).
    formatting = pkgs.runCommand "check-formatting" { nativeBuildInputs = [ pkgs.nixfmt-tree ]; } ''
      cp -r ${root} src && chmod -R u+w src && cd src
      treefmt --ci --no-cache
      touch $out
    '';

    # `nix flake check` evaluates every NixOS host but not homeConfigurations: evaluate (not
    # build) each one's activation package, so a broken Home Manager config fails here too.
    home-eval = pkgs.writeText "home-eval" (
      lib.concatMapAttrsStringSep "\n" (
        name: home: "${name} ${builtins.unsafeDiscardStringContext home.activationPackage.drvPath}"
      ) homeConfigurations
    );
  };
}
