{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.eve-online;
in
{
  imports =
    map
      (name: lib.mkAliasOptionModule [ "programs" "eve-online" name ] [ "services" "eve-online" name ])
      [
        "enable"
        "package"
      ];

  options.services.eve-online = import ./options.nix { inherit lib pkgs cfg; };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.system == "x86_64-linux";

        message = "EVE Online requires x86_64-linux.";
      }
    ];

    environment.systemPackages = [ cfg.package ];

    hardware.graphics = {
      enable = true;

      enable32Bit = true;
    };

    systemd.user.services.eve-online = {
      description = "EVE Online launcher (Wine)";

      partOf = [ "graphical-session.target" ];

      after = [ "graphical-session.target" ];

      wantedBy = lib.optional cfg.autoStart "graphical-session.target";

      serviceConfig = {
        ExecStart = lib.getExe cfg.package;

        Restart = "no";

        KillMode = "control-group";

        TimeoutStopSec = 30;

        UMask = "0077";
      };
    };
  };
}
