{
  description = "colemickens - nixos configs, custom packages, misc";

  inputs = {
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

    # pinned to PR #924 so `nh os switch`/`boot` in a specialisation doesn't
    # overwrite GRUB's default entry with the specialisation, see AGENTS-TODO.md
    nh.url = "github:nix-community/nh/pull/924/head";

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
    # dogfood determinate-nixd main (zeph, raisin, manzanix). pinned by rev, since
    # branch/main is mutable and breaks the locked hash whenever main moves
    determinate.inputs."determinate-nixd-x86_64-linux" = {
      url = "https://install.determinate.systems/determinate-nixd/rev/4f488352eed339739805be6c070d4d753869b762/x86_64-linux";
      flake = false;
    };
    determinate.inputs."determinate-nixd-aarch64-linux" = {
      url = "https://install.determinate.systems/determinate-nixd/rev/4f488352eed339739805be6c070d4d753869b762/aarch64-linux";
      flake = false;
    };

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
    gpui-shell.url = "github:colemickens/gpui-shell?ref=colemickens/main";
    gpui-shell.inputs."nixpkgs".follows = "nixos-unstable";
    cardwire.url = "github:OpenGamingCollective/cardwire";
    cardwire.inputs."nixpkgs".follows = "nixos-unstable";

    # bootvine
    bootvine.url = "git+https://codeberg.org/wvhulle/bootvine";
    bootvine.inputs."nixpkgs".follows = "nixos-unstable";

    aurora.url = "github:colemickens/nixos-aurora/?ref=colemickens/main";
    aurora.inputs.nixpkgs.follows = "nixos-unstable";

    spotifast.url = "github:crmne/spotifast";
    spotifast.inputs.nixpkgs.follows = "nixos-unstable";

    # rex (superlogical's terminal multiplexer, prebuilt)
    rex.url = "https://pkgs.superlogical.com/rex/nix/stable.tar.gz";
    rex.inputs.nixpkgs.follows = "nixos-unstable";

    # rex-rune (unofficial native client for rex)
    # keeps its own nixpkgs: it needs a recent Rust and Zig, and its binary cache
    # (rex-rune.cachix.org) only has builds against that pin
    rex-rune.url = "github:shuv1337/rex-rune";

    # rexia (native linux client for rex)
    # no nixpkgs follows: its binary cache only has builds with its own nixpkgs
    rexia.url = "github:hackrdotsh/rexia";
  };

  outputs =
    inputs:
    let
      inherit (inputs.nixos-unstable) lib;
      linuxSystems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      darwinSystem = "aarch64-darwin";
      forAllSystems = lib.genAttrs (linuxSystems ++ [ darwinSystem ]);

      importPkgs =
        extraConfig:
        forAllSystems (
          system:
          import inputs.nixos-unstable {
            inherit system;
            config = {
              allowAliases = false;
            }
            // extraConfig;
          }
        );
      pkgs = importPkgs { };
      pkgsUnfree = importPkgs { allowUnfree = true; };

      riscvCross = {
        system = "riscv64-linux";
        nixpkgs = inputs.nixpkgs-riscv;
        modules = [ { nixpkgs.buildPlatform.system = "x86_64-linux"; } ];
      };

      hosts = {
        raisin.system = "x86_64-linux";
        zeph.system = "x86_64-linux";
        manzanix.system = "aarch64-linux";

        jupitertwo = riscvCross // {
          path = ./hosts/jupitertwo/cross.nix;
        };
        installer-riscv64 = riscvCross // {
          path = ./images/installer/configuration-sdcard-riscv64.nix;
        };
      };

      mkHost =
        name:
        {
          nixpkgs ? inputs.nixos-unstable,
          path ? ./hosts/${name}/configuration.nix,
          modules ? [ ],
          ...
        }:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs; };
          modules = [ path ] ++ modules;
        };

      nixosConfigurations = lib.mapAttrs mkHost hosts;
      toplevels = lib.mapAttrs (_: host: host.config.system.build.toplevel) nixosConfigurations;

      darwinConfigurations.manzana = inputs.nix-darwin.lib.darwinSystem {
        system = darwinSystem;
        modules = [ ./darwinConfigs/manzana/configuration.nix ];
        specialArgs = { inherit inputs; };
      };

      installerOutputs =
        system:
        let
          installer = mkHost "installer" {
            path = ./images/installer/iso.nix;
            modules = [ { nixpkgs.hostPlatform.system = system; } ];
          };
          build = installer.config.system.build;
        in
        {
          installer = build.toplevel;
          installer-iso = build.isoImage;
        };

      extra = lib.genAttrs linuxSystems installerOutputs // {
        aarch64-darwin = { };
        riscv64-linux = rec {
          installer = toplevels.installer-riscv64;
          installer-sdimage = nixosConfigurations.installer-riscv64.config.system.build.sdImage;
          installer-sdimage-bits = installer-sdimage.inputDerivation;
        };
      };
    in
    lib.recursiveUpdate
      {
        inherit
          darwinConfigurations
          nixosConfigurations
          toplevels
          extra
          ;
        inherit pkgs pkgsUnfree;
      }
      {
        formatter = forAllSystems (system: pkgs.${system}.nixfmt);
        checks = forAllSystems (
          system:
          let
            nativeHosts = lib.filterAttrs (_: host: host.system == system) hosts;
            linuxChecks = lib.mapAttrs' (
              name: _: lib.nameValuePair "toplevel-${name}" toplevels.${name}
            ) nativeHosts;
            darwinChecks = lib.optionalAttrs (system == darwinSystem) (
              lib.mapAttrs' (
                name: host: lib.nameValuePair "darwinConfig-${name}" host.system
              ) darwinConfigurations
              // (
                let
                  inherit (inputs.nixpkgs-unstable.legacyPackages.${system}) callPackage;
                in
                {
                  # For hosts/manzanix/macos-run-as-vm.sh --graphics=zink. The guest's
                  # Mesa is in manzanix's toplevel.
                  manzanix-vm-qemu = callPackage ./hosts/manzanix/vm-qemu.nix { };
                  manzanix-vm-kosmickrisp = callPackage ./hosts/manzanix/vm-mesa-host.nix { };
                }
              )
            );
          in
          linuxChecks
          // darwinChecks
          // lib.optionalAttrs (system == "x86_64-linux") {
            manzanix-aurora-fex-mesa = nixosConfigurations.manzanix.config.aurora.fexMesa.package;
            # Gets the inputs' sources into the binary cache, so that evaluation
            # does not depend on the servers they come from. CI only uploads build
            # outputs and what they refer to, and fetching an input is not a build.
            # The paths are the same on every system, so one system is enough.
            # Includes inputs of inputs, except for the few huge ones.
            flake-input-sources =
              let
                children =
                  prefix: inputs:
                  lib.mapAttrsToList (name: input: {
                    name = "${prefix}${name}";
                    # not outPath, which lazy trees make different for each input
                    key = input.narHash;
                    inherit input;
                  }) (removeAttrs inputs [ "self" ]);
                all = builtins.genericClosure {
                  startSet = children "" inputs;
                  operator = i: children "${i.name}." (i.input.inputs or { });
                };
                isHuge = i: builtins.match ".*\\.(nixpkgs.*|puredarwin)" i.name != null;
              in
              pkgs.${system}.linkFarm "flake-input-sources" (
                map (i: {
                  inherit (i) name;
                  path = i.input;
                }) (lib.filter (i: !isHuge i) all)
              );
          }
        );
      };
}
