{
  description = "NixOS configuration (Plasma 6 + Konveyor + standalone Home Manager)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    konveyor = {
      url = "github:DevL0rd/Konveyor";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
      inputs.plasma-manager.follows = "plasma-manager";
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

    # Omarchy (MIT): its Quickshell desktop shell, scripts and Hyprland defaults, packaged in
    # pkgs/omarchy-shell. Pinned to a release tag; bump the tag to update.
    omarchy = {
      url = "github:basecamp/omarchy/v4.6.0";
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

      # Each host lives in ./hosts/<hostName> and picks the shared modules it needs.
      # The output name equals the hostname, so `nixos-rebuild switch --flake .` selects it automatically.
      mkHost =
        hostName:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [
            ./hosts/${hostName}
            { networking.hostName = hostName; }
          ];
        };

      # Standalone Home Manager for marco (`nh home switch`, no root): only what should update
      # without a password. Each host picks its parts in ./hosts/<hostName>/home.nix.
      # The output name is user@hostname, so `nh home switch` selects it automatically.
      mkHome =
        hostName:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            system = "x86_64-linux";
            config.allowUnfree = true;
          };
          extraSpecialArgs = { inherit inputs hostName; };
          modules = [ ./hosts/${hostName}/home.nix ];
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
      checks.x86_64-linux.formatting =
        pkgs.runCommand "check-formatting" { nativeBuildInputs = [ pkgs.nixfmt-tree ]; }
          ''
            cp -r ${self} src && chmod -R u+w src && cd src
            treefmt --ci --no-cache
            touch $out
          '';
    };
}
