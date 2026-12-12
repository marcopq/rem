# rem, the distro: its NixOS and Home Manager modules, `lib.mkFlake` (which builds a user's repo
# into hosts) and the template of a user's repo, plus the formatter and the checks.
{
  description = "rem: NixOS with Hyprland and Omarchy's shell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative partitioning: every host gets disko's module (a host's disko.nix uses it).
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
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;
      pkgs = nixpkgs.legacyPackages.x86_64-linux;

      # The template user repo, built as a user's flake would build it (its rem is this one).
      template = self.lib.mkFlake {
        inputs.rem = self;
        root = ./template;
      };

      # What rem's CI (.github/workflows/update.yml) builds before it publishes an update: a
      # user's repo (ci/) whose machine has every switch on.
      ci = self.lib.mkFlake {
        inputs.rem = self;
        root = ./ci;
      };
      ciHost = ci.nixosConfigurations.ci;

      # A repo's hosts, evaluated (not built): system, VM variant, and Home Manager.
      hostsEval =
        name: repo:
        pkgs.writeText name (
          lib.concatLines (
            lib.mapAttrsToList (
              name: host:
              "${name} ${builtins.unsafeDiscardStringContext host.config.system.build.toplevel.drvPath}"
            ) repo.nixosConfigurations
            ++ lib.mapAttrsToList (
              name: host: "${name}-vm ${builtins.unsafeDiscardStringContext host.config.system.build.vm.drvPath}"
            ) repo.nixosConfigurations
            ++ lib.mapAttrsToList (
              name: home: "${name} ${builtins.unsafeDiscardStringContext home.activationPackage.drvPath}"
            ) repo.homeConfigurations
          )
        );

      # rem's own packages, for the checks below (no host-specific package is used there).
      ownPkgs = import ./pkgs {
        inherit pkgs inputs;
        hostName = "check";
        user = "check";
      };
    in
    {
      # The distro's system modules, for every host. rem's own flake inputs reach them as the
      # `remInputs` module argument, whatever the user's flake calls its inputs.
      nixosModules.default = {
        imports = [
          ./os
          inputs.disko.nixosModules.disko
        ];
        _module.args.remInputs = inputs;
      };

      # The distro's Home Manager modules. They need the host's system config as `osConfig`.
      homeModules.default = {
        imports = [
          ./home
          inputs.nix-index-database.homeModules.nix-index
        ];
        _module.args.remInputs = inputs;
      };

      # A user's repo is `outputs = inputs: inputs.rem.lib.mkFlake { inherit inputs; };`.
      lib.mkFlake = import ./lib/mkFlake.nix inputs;

      # `nix flake init -t <rem>`: a new user's repo.
      templates.default = {
        path = ./template;
        description = "A user's repo on top of rem: user/, user/config/ and hosts/";
      };

      # For CI only (`nix flake check` skips legacyPackages, so rem-build does not build them).
      # `system` and `home`: ci/'s machine, built in full. `cached`: what users download from a
      # cache instead of compiling, so an update that would make them compile it is not
      # published: the CachyOS kernel (lantian's cache) and the agents (numtide's).
      legacyPackages.x86_64-linux.ci = {
        system = ciHost.config.system.build.toplevel;
        home = (lib.head (lib.attrValues ci.homeConfigurations)).activationPackage;
        cached = {
          kernel = ciHost.config.boot.kernelPackages.kernel;
          inherit (inputs.llm-agents.packages.x86_64-linux)
            t3code
            claude-code
            antigravity-cli
            antigravity-hub
            ;
        };
      };

      # `nix fmt` formats every .nix file in the repo with the official formatter (nixfmt via treefmt).
      formatter.x86_64-linux = pkgs.nixfmt-tree;

      checks.x86_64-linux = {
        # `nix flake check` fails if any .nix file is not formatted.
        formatting = pkgs.runCommand "check-formatting" { nativeBuildInputs = [ pkgs.nixfmt-tree ]; } ''
          cp -r ${self} src && chmod -R u+w src && cd src
          treefmt --ci --no-cache
          touch $out
        '';

        # The template's hosts and CI's, evaluated. rem has no hosts of its own, so this is what
        # checks that the modules evaluate, the optional ones (ci/) too.
        template-eval = hostsEval "template-eval" template;
        ci-eval = hostsEval "ci-eval" ci;
      }
      # Each of rem's shell plugins, validated (pkgs/rem-plugins).
      // lib.mapAttrs' (id: drv: lib.nameValuePair "rem-plugin-${id}" drv) ownPkgs.rem-plugins.plugins
      # Each package's own tests (pkgs/<name>/tests, its `passthru.tests`), under its name.
      // lib.concatMapAttrs (
        name: pkg:
        lib.optionalAttrs (builtins.pathExists ./pkgs/${name}/tests/default.nix) {
          ${name} = pkg.tests;
        }
      ) ownPkgs;
    };
}
