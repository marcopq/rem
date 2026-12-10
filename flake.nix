# The flake: every host's NixOS and Home Manager configs, the formatter and the checks.
{
  description = "NixOS configuration (Hyprland + Omarchy's shell + standalone Home Manager)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative partitioning (only used when installing a host).
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Prebuilt nix-index database (command-not-found for fish + comma).
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Do NOT set inputs.nixpkgs.follows here so prebuilt binary cache hashes match.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";

    # Coding agents (T3 Code, Claude Code), updated daily. No follows: keeps numtide's cache hits.
    llm-agents.url = "github:numtide/llm-agents.nix";

    # Nixarchy (MIT): the Omarchy release to package (the one its own flake.lock pins, read in
    # pkgs/default.nix), recipes for Omarchy's apps (pkgs/apps/*.nix) and patches
    # (pkgs/omarchy/*.patch, pkgs/quickshell/*.patch), so Omarchy and the patches move together.
    # flake = false keeps flake.lock to one node.
    nixarchy = {
      url = "github:olafkfreund/nixarchy";
      flake = false;
    };

    # CachyOS's system settings and scripts; pkgs/cachyos-settings installs the ones we use.
    cachyos-settings = {
      url = "github:CachyOS/CachyOS-Settings";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      ...
    }@inputs:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      hosts = [
        "nixos-vm"
        "desktop"
      ];

      # Each host is ./os (the distro), ./user/os.nix (the user's own settings) and
      # ./hosts/<hostName> (the host's differences).
      # The output name equals the hostname, so `nixos-rebuild switch --flake .` selects it automatically.
      mkHost =
        hostName:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            ./os
            ./user/os.nix
            ./hosts/${hostName}
            { networking.hostName = hostName; }
          ];
        };

      # Standalone Home Manager for marco (`nh home switch`, no root): only what should update
      # without a password. ./home is the distro's, ./user/home.nix the user's own settings and
      # ./hosts/<hostName>/home.nix each host's differences.
      # The output name is user@hostname, so `nh home switch` selects it automatically.
      mkHome =
        hostName:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            system = "x86_64-linux";
            config.allowUnfree = true;
          };
          extraSpecialArgs = {
            inherit inputs hostName;
            # The host's system config: home/ modules follow its switches (rem.<module>.enable),
            # as when Home Manager runs inside NixOS.
            osConfig = self.nixosConfigurations.${hostName}.config;
          };
          modules = [
            ./home
            ./user/home.nix
            ./hosts/${hostName}/home.nix
          ];
        };

      # The flake's own packages, for the checks below (no host-specific package is used there).
      ownPkgs = import ./pkgs {
        inherit pkgs inputs;
        hostName = "check";
      };
    in
    {
      nixosConfigurations = nixpkgs.lib.genAttrs hosts mkHost;

      homeConfigurations = nixpkgs.lib.listToAttrs (
        map (hostName: nixpkgs.lib.nameValuePair "marco@${hostName}" (mkHome hostName)) hosts
      );

      # `nix fmt` formats every .nix file in the repo with the official formatter (nixfmt via treefmt).
      formatter.x86_64-linux = pkgs.nixfmt-tree;

      # `nix flake check` fails if any .nix file is not formatted (besides evaluating every host).
      checks.x86_64-linux = {
        formatting = pkgs.runCommand "check-formatting" { nativeBuildInputs = [ pkgs.nixfmt-tree ]; } ''
          cp -r ${self} src && chmod -R u+w src && cd src
          treefmt --ci --no-cache
          touch $out
        '';

        # `nix flake check` evaluates every NixOS host but not homeConfigurations: evaluate (not
        # build) each one's activation package, so a broken home/ fails here too.
        home-eval = pkgs.writeText "home-eval" (
          nixpkgs.lib.concatMapAttrsStringSep "\n" (
            name: home: "${name} ${builtins.unsafeDiscardStringContext home.activationPackage.drvPath}"
          ) self.homeConfigurations
        );
      }
      # Each of rem's shell plugins, validated (pkgs/rem-plugins).
      // nixpkgs.lib.mapAttrs' (
        id: drv: nixpkgs.lib.nameValuePair "rem-plugin-${id}" drv
      ) ownPkgs.rem-plugins.plugins
      # Each package's own tests (pkgs/<name>/tests, its `passthru.tests`), under its name.
      // nixpkgs.lib.concatMapAttrs (
        name: pkg:
        nixpkgs.lib.optionalAttrs (builtins.pathExists ./pkgs/${name}/tests/default.nix) {
          ${name} = pkg.tests;
        }
      ) ownPkgs;
    };
}
