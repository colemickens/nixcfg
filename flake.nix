{
  description = "colemickens - nixos configs, custom packges, misc";

  inputs = {
    lib-aggregate.url = "github:nix-community/lib-aggregate";

    nixos-unstable.url = "github:colemickens/nixpkgs?ref=colemickens/nixos-unstable";
    nixpkgs-unstable.url = "github:colemickens/nixpkgs?ref=colemickens/nixpkgs-unstable";
    nixpkgs-riscv.url = "github:colemickens/nixpkgs?ref=colemickens/riscv";

    home-manager.url = "github:colemickens/home-manager?ref=colemickens/main";
    home-manager.inputs."nixpkgs".follows = "nixos-unstable";
    nixos-hardware.url = "github:colemickens/nixos-hardware?ref=colemickens/main";
    sops-nix.url = "github:Mic92/sops-nix/master";
    sops-nix.inputs."nixpkgs".follows = "nixos-unstable";
    lanzaboote.url = "github:nix-community/lanzaboote";

    ucodenix.url = "github:e-tho/ucodenix";

    nix-darwin.url = "github:nix-darwin/nix-darwin";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs-unstable";

    nh.url = "github:nix-community/nh";

    # mitos (fork of helix)
    mitos.url = "github:mitos-editor/mitos";
    mitos.inputs.nixpkgs.follows = "nixos-unstable";

    # preservation
    preservation.url = "github:nix-community/preservation";

    # random dev tools:
    ghostty.url = "github:ghostty-org/ghostty";
    ghostty.inputs."nixpkgs".follows = "nixos-unstable";

    # determinate
    determinate.url = "github:DeterminateSystems/determinate";

    # microvm
    microvm.url = "github:microvm-nix/microvm.nix";
    microvm.inputs."nixpkgs".follows = "nixos-unstable";

    # llm-agents
    llm-agents.url = "github:colemickens/llm-agents.nix?ref=colemickens/main";

    # chock
    chock.url = "github:LilithSemi/chock";

    # underclass
    underclass.url = "github:ghuntley/underclass";

    # autolith
    autolith.url = "github:lambda-symbolics/autolith";

    # new desktop setup maybe?
    biri.url = "github:barrulus/biri";
    biri.inputs."nixpkgs".follows = "nixos-unstable";
    tidewm.url = "github:Fi3w0/TideWM";
    tidewm.inputs."nixpkgs".follows = "nixos-unstable";
    gpui-shell.url = "github:andre-brandao/gpui-shell";
    gpui-shell.inputs."nixpkgs".follows = "nixos-unstable";
    cardwire.url = "github:OpenGamingCollective/cardwire";
    cardwire.inputs."nixpkgs".follows = "nixos-unstable";
    # keep denial's nixpkgs pin to preserve the denial.cachix.org engine cache key
    # pinned to v0.6.10 (newest rev whose denial-flutter-engine-raw is cached on denial.cachix.org)
    denial.url = "github:denialwm/denial/21c042b830bc298f96a570dc20cdecbcecefd040";

    # bootvine
    bootvine.url = "git+https://codeberg.org/wvhulle/bootvine";
    bootvine.inputs."nixpkgs".follows = "nixos-unstable";

    aurora.url = "github:colemickens/nixos-aurora/?ref=colemickens/main";
    aurora.inputs.nixpkgs.follows = "nixos-unstable";

    spotifast.url = "github:crmne/spotifast";
    spotifast.inputs.nixpkgs.follows = "nixos-unstable";
  };

  ## OUTPUTS ##################################################################
  outputs =
    inputs:
    let
      defaultSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems =
        f:
        inputs.nixpkgs.lib.genAttrs defaultSystems (
          system:
          f {
            inherit system;
            pkgs = import inputs.nixpkgs {
              inherit system;
              overlays = [
                inputs.self.overlays.default
              ];
              config.allowAliases = false;
              config.allowUnfree = true;
            };
          }
        );

      lib = inputs.lib-aggregate.lib;

      importPkgs =
        npkgs: extraCfg:
        (lib.genAttrs defaultSystems (
          system:
          import npkgs {
            inherit system;
            config = ({ allowAliases = false; } // extraCfg);
          }
        ));
      pkgs = importPkgs inputs.nixos-unstable { };
      pkgsUnfree = importPkgs inputs.nixos-unstable { allowUnfree = true; };

      mkSystem =
        n: _v:
        let
          defaults = {
            pkgs = inputs.nixos-unstable;
            path = ./hosts/${n}/configuration.nix;
            extraConfig = [ { } ];
          };
          v = defaults // _v;
        in
        (v.pkgs.lib.nixosSystem {
          modules = [ v.path ] ++ v.extraConfig;
          specialArgs.inputs = inputs;
        });

      ## NIX-DARWN
      darwinConfigurationsEx = {
        "aarch64-darwin" = {
          manzana = inputs.nix-darwin.lib.darwinSystem {
            system = "aarch64-darwin";
            modules = [
              ./darwinConfigs/manzana/configuration.nix
            ];
            specialArgs = { inherit inputs; };
          };
        };
        "aarch64-linux" = { };
        "x86_64-linux" = { };
      };
      darwinConfigurations = (
        lib.foldl' (op: nul: nul // op) { } (lib.attrValues darwinConfigurationsEx)
      );

      ## NIXOS CONFIGS + TOPLEVELS ############################################
      nixosConfigsEx = {
        "x86_64-linux" = {
          raisin = { };
          zeph = { };
        };
        "riscv64-linux" = {
          jupitertwo = {
            path = ./hosts/jupitertwo/cross.nix;
            pkgs = inputs.nixpkgs-riscv;
            extraConfig = [ { nixpkgs.buildPlatform.system = "x86_64-linux"; } ];
          };
          installer-riscv64 = {
            path = ./images/installer/configuration-sdcard-riscv64.nix;
            pkgs = inputs.nixpkgs-riscv;
            extraConfig = [ { nixpkgs.buildPlatform.system = "x86_64-linux"; } ];
          };
        };
        "aarch64-linux" = {
          manzanix = { };
        };
        "aarch64-darwin" = { };
      };
      nixosConfigs = (lib.foldl' (op: nul: nul // op) { } (lib.attrValues nixosConfigsEx));
      nixosConfigurations = (lib.mapAttrs (n: v: (mkSystem n v)) nixosConfigs);
      toplevels = (lib.mapAttrs (_: v: v.config.system.build.toplevel) nixosConfigurations);

      ## SPECIAL OUTPUTS ######################################################
      extra = {
        x86_64-linux = {
          installer =
            (mkSystem "installer-x86_64" {
              path = ./images/installer/configuration-iso-x86_64.nix;
            }).config.system.build.toplevel;
        };
        aarch64-linux = {
          installer =
            (mkSystem "installer-aarch64" {
              path = ./images/installer/configuration-iso-aarch64.nix;
            }).config.system.build.toplevel;
        };
        aarch64-darwin = { };
        riscv64-linux = rec {
          installer = nixosConfigurations.installer-riscv64.config.system.build.toplevel;
          installer-sdimage = nixosConfigurations.installer-riscv64.config.system.build.sdImage;
          installer-sdimage-bits = installer-sdimage.inputDerivation;
        };
      };

      nixosModules = { };
      overlays = { };
    in
    lib.recursiveUpdate
      ({
        inherit
          darwinConfigurations
          darwinConfigurationsEx
          nixosConfigs
          nixosConfigsEx
          nixosConfigurations
          toplevels
          ;
        inherit nixosModules overlays;
        inherit extra;
        inherit pkgs pkgsUnfree;
      })
      (
        ## SYSTEM-SPECIFIC OUTPUTS ############################################
        lib.flake-utils.eachSystem defaultSystems (system: {
          formatter = pkgs.${system}.nixfmt;

          checks =
            let
              # c_packages = lib.mapAttrs' (
              #   n: lib.nameValuePair "package-${n}"
              # ) inputs.self.legacyPackages.${system};
              # c_devShells = lib.mapAttrs' (
              #   n: v: lib.nameValuePair "devShell-${n}" v.inputDerivation
              # ) inputs.self.devShells.${system};
              c_toplevels = lib.mapAttrs' (
                n: v: (lib.nameValuePair "toplevel-${n}" v.config.system.build.toplevel)
              ) (lib.mapAttrs (n: v: (mkSystem n v)) nixosConfigsEx.${system});
              c_darwinConfigs = lib.mapAttrs' (
                n: v: (lib.nameValuePair "darwinConfig-${n}" v.system)
              ) darwinConfigurationsEx.${system};
              c_extra = lib.optionalAttrs (system == "x86_64-linux") {
                manzanix-aurora-fex-mesa = nixosConfigurations.manzanix.config.aurora.fexMesa.package;
              };
            in
            # c_packages // c_devShells //
            (
              c_toplevels // c_darwinConfigs // c_extra
            );
        })
      );
}
