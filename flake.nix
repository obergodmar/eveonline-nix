{
  description = "Official EVE Online launcher with a persistent Wine environment";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";

      pkgs = import nixpkgs {
        inherit system;

        config.allowUnfree = true;
      };

      package = pkgs.callPackage ./nix/package.nix { };

      testSystem = nixpkgs.lib.nixosSystem {
        inherit system;

        modules = [
          self.nixosModules.default
          (_: {
            programs.eve-online.enable = true;

            services.eve-online.gamescope.enable = true;

            nixpkgs.config.allowUnfree = true;

            boot.loader.grub.enable = false;

            fileSystems."/" = {
              device = "/dev/vda";

              fsType = "ext4";
            };

            system.stateVersion = "26.05";

          })
        ];
      };
    in
    {
      packages.${system} = {
        default = package;

        eve-online = package;

        eve-online-gamescope = package.override { gamescopeEnable = true; };
      };

      apps.${system}.default = {
        type = "app";

        meta.description = "Run the official EVE Online launcher under Wine";

        program = "${package}/bin/eve-online";
      };

      nixosModules.default = import ./nix/module.nix;

      nixosModules.eve-online = self.nixosModules.default;

      checks.${system} = {
        inherit package;

        module-contract = import ./nix/module-contract.nix {
          inherit nixpkgs system pkgs;

          module = self.nixosModules.default;
        };

        nixos-vm = pkgs.callPackage ./nix/module-test.nix { module = self.nixosModules.default; };

        nixos-system = testSystem.config.system.build.toplevel;

        runtime =
          pkgs.runCommand "eve-runtime-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.jq
                pkgs.util-linux
              ];
            }
            ''
              bash ${./tests/runtime.sh} ${./scripts/eve-online.sh}
              touch "$out"
            '';
      };

      formatter.${system} = pkgs.nixfmt;
    };
}
