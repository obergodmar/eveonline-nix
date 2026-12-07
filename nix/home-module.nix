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

    home.packages = [ cfg.package ];
    # Prefix creation remains in the launcher. Activation must not install or
    # move game data, and null must preserve the NixOS module's runtime default.
    systemd.user.services.eve-online = {
      Unit = {
        Description = "EVE Online launcher (Wine)";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Install.WantedBy = lib.optional cfg.autoStart "graphical-session.target";
      Service = {
        ExecStart = lib.getExe cfg.package;
        Restart = "no";
        KillMode = "control-group";
        TimeoutStopSec = 30;
        UMask = "0077";
      };
    };
  };
}
