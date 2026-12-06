{
  nixpkgs,
  system,
  module,
  pkgs,
}:
let
  rejects = arguments: !(builtins.tryEval (pkgs.callPackage ./package.nix arguments).drvPath).success;

  disabled = nixpkgs.lib.nixosSystem {
    inherit system;

    modules = [
      module
      { system.stateVersion = "26.05"; }
    ];
  };

  configured = nixpkgs.lib.nixosSystem {
    inherit system;

    modules = [
      module
      {
        system.stateVersion = "26.05";

        nixpkgs.config.allowUnfree = true;

        services.eve-online = {
          enable = true;

          prefix = "~/Games/EVE";

          autoStart = true;

          wine = {
            dpi = 158;

            windowsVersion = "win11";

            dllOverrides."winemenubuilder.exe" = "";
          };

          dxvk.hud = "fps";

          dxvk.config = "dxgi.maxFrameRate = 144";

          environment.WINEESYNC = "1";
        };
      }
    ];
  };

  overridden = nixpkgs.lib.nixosSystem {
    inherit system;

    modules = [
      module
      {
        system.stateVersion = "26.05";

        programs.eve-online = {
          enable = true;

          package = pkgs.hello;
        };
      }
    ];
  };
in
assert rejects { wineDpi = 0; };

assert rejects { wineDpi = "150%"; };

assert rejects { prefix = "relative/path"; };

assert rejects { environment.WINEPREFIX = "/tmp/unmanaged"; };

assert rejects { dllOverrides.dxgi = "b"; };

assert !disabled.config.programs.eve-online.enable;

assert !disabled.config.hardware.graphics.enable;

assert builtins.elem pkgs.hello overridden.config.environment.systemPackages;

assert overridden.config.hardware.graphics.enable32Bit;

assert overridden.config.services.eve-online.enable;

assert overridden.config.systemd.user.services.eve-online.wantedBy == [ ];

assert
  configured.config.systemd.user.services.eve-online.wantedBy == [ "graphical-session.target" ];

pkgs.runCommand "eve-module-contract" { } ''
  script=${configured.config.services.eve-online.package}/bin/eve-online
  grep -F "export EVE_DEFAULT_PREFIX='~/Games/EVE'" "$script"
  grep -F 'export EVE_WINE_DPI=158' "$script"
  grep -F 'export EVE_WINDOWS_VERSION=win11' "$script"
  grep -F 'export DXVK_HUD=fps' "$script"
  grep -F 'export WINEESYNC=1' "$script"
  touch "$out"
''
