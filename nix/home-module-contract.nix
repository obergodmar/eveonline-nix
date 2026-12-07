{
  home-manager,
  pkgs,
  module,
  nixosModule,
  nixpkgs,
  system,
}:
let
  mkHome =
    extra:
    home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        module
        {
          home = {
            username = "player";
            homeDirectory = "/home/player";
            stateVersion = "26.05";
          };
        }
        extra
      ];
    };
  disabled = mkHome { };
  defaultHome = mkHome { services.eve-online.enable = true; };
  configured = mkHome {
    services.eve-online = {
      enable = true;
      prefix = "/games/eve-online";
      autoStart = true;
      wine.dpi = 158;
    };
  };
  overridden = mkHome {
    programs.eve-online = {
      enable = true;
      package = pkgs.hello;
    };
  };
  nixos = nixpkgs.lib.nixosSystem {
    inherit system;
    modules = [
      nixosModule
      {
        nixpkgs.pkgs = pkgs;
        system.stateVersion = "26.05";
        services.eve-online.enable = true;
      }
    ];
  };
  unit = defaultHome.config.systemd.user.services.eve-online;
in
assert !(disabled.config.systemd.user.services ? eve-online);
assert
  disabled.config.home.packages == [ ]
  || !(builtins.elem disabled.config.services.eve-online.package disabled.config.home.packages);
assert defaultHome.config.services.eve-online.prefix == null;
# Identical packages mean the runtime prefix precedence/defaults are preserved.
assert
  defaultHome.config.services.eve-online.package.outPath
  == nixos.config.services.eve-online.package.outPath;
# Home Manager adds Environment and normalizes ExecStart to a list.
assert
  unit.Service.ExecStart == [ nixos.config.systemd.user.services.eve-online.serviceConfig.ExecStart ];
assert
  builtins.removeAttrs
    (builtins.intersectAttrs nixos.config.systemd.user.services.eve-online.serviceConfig unit.Service)
    [ "ExecStart" ]
  == builtins.removeAttrs nixos.config.systemd.user.services.eve-online.serviceConfig [ "ExecStart" ];
assert unit.Install.WantedBy == [ ];
assert unit.Unit.PartOf == [ "graphical-session.target" ];
assert
  configured.config.systemd.user.services.eve-online.Install.WantedBy
  == [ "graphical-session.target" ];
assert builtins.elem pkgs.hello overridden.config.home.packages;
assert overridden.config.services.eve-online.enable;
assert builtins.all (a: a.assertion) configured.config.assertions;
pkgs.runCommand "eve-home-module-contract" { } ''
  script=${configured.config.services.eve-online.package}/bin/eve-online
  grep -F "export EVE_DEFAULT_PREFIX=/games/eve-online" "$script"
  grep -F 'export EVE_WINE_DPI=158' "$script"
  # Build actual HM activation and unit generation, not just option values.
  test -e ${configured.activationPackage}/activate
  test -f ${configured.config.xdg.configFile."systemd/user/eve-online.service".source}
  touch "$out"
''
