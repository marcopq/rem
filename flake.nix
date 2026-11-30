{
  description = "NixOS configuration (Plasma 6 + Konveyor + Home Manager)";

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

    # Do NOT set inputs.nixpkgs.follows here so prebuilt binary cache hashes match.
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
  };

  outputs =
    { nixpkgs, ... }@inputs:
    let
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
    in
    {
      nixosConfigurations = nixpkgs.lib.genAttrs [
        "nixos-vm"
        "desktop"
      ] mkHost;
    };
}
