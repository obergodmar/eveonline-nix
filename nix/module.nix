{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.eve-online;

  prefixType = lib.types.nullOr (
    lib.types.addCheck lib.types.str (value: lib.hasPrefix "/" value || lib.hasPrefix "~/" value)
  );
in
{
  imports =
    map
      (name: lib.mkAliasOptionModule [ "programs" "eve-online" name ] [ "services" "eve-online" name ])
      [
        "enable"
        "package"
      ];

  options.services.eve-online = {
    enable = lib.mkEnableOption "the official EVE Online launcher under Wine";

    prefix = lib.mkOption {
      type = prefixType;

      default = null;

      example = "~/Games/eve-online";

      description = "Wine prefix: an absolute path or a path starting with ~/. Null uses the per-user XDG data directory. Never use a shared prefix for different users.";
    };

    autoStart = lib.mkOption {
      type = lib.types.bool;

      default = false;

      description = "Start the user service with graphical-session.target. Requires a desktop that manages this target and imports its display environment into the user manager.";
    };

    wine = {
      package = lib.mkOption {
        type = lib.types.package;

        default = pkgs.wineWow64Packages.stagingFull;

        description = "WoW64 Wine with an embedded Mono MSI; use a Full variant.";
      };

      windowsVersion = lib.mkOption {
        type = lib.types.enum [
          "win10"
          "win11"
        ];

        default = "win10";

        description = "Windows version configured in the managed prefix.";
      };

      dpi = lib.mkOption {
        type = lib.types.nullOr (
          lib.types.either (lib.types.enum [ "auto" ]) (lib.types.ints.between 96 480)
        );

        default = "auto";

        example = 158;

        description = "Wine DPI at startup. Auto uses the primary enabled KDE output scale; unavailable detection preserves the prefix setting. Null leaves DPI unmanaged. Applies to the entire prefix, not individual monitors.";
      };

      debug = lib.mkOption {
        type = lib.types.str;

        default = "-all";

        example = "+timestamp,+seh";

        description = "Default WINEDEBUG value; a runtime WINEDEBUG takes precedence.";
      };

      dllOverrides = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.enum [
            ""
            "n"
            "b"
            "n,b"
            "b,n"
          ]
        );

        default = { };

        example = {
          "winemenubuilder.exe" = "";
        };

        description = "Additional WINEDLLOVERRIDES entries. Managed DXVK DLLs and bootstrap CLR/MSHTML overrides are reserved.";
      };
    };

    dxvk = {
      package = lib.mkOption {
        type = lib.types.package;

        default = pkgs.dxvk;

        description = "DXVK package exposing dxvk32 and dxvk64 passthru attributes.";
      };

      hud = lib.mkOption {
        type = lib.types.nullOr lib.types.str;

        default = null;

        example = "fps,frametimes";

        description = "DXVK_HUD setting; null keeps the caller's environment.";
      };

      config = lib.mkOption {
        type = lib.types.lines;

        default = "";

        example = "dxgi.maxFrameRate = 144";

        description = "Contents of the immutable DXVK_CONFIG_FILE. Empty uses upstream defaults.";
      };
    };

    gamescope = {
      enable = lib.mkEnableOption "an isolated Gamescope virtual screen for the launcher and game";

      width = lib.mkOption {
        type = lib.types.ints.between 1 16384;

        default = 2560;

        description = "Fixed virtual screen width presented to Wine, in pixels.";
      };

      height = lib.mkOption {
        type = lib.types.ints.between 1 16384;

        default = 1440;

        description = "Fixed virtual screen height presented to Wine, in pixels.";
      };

      fullscreen = lib.mkOption {
        type = lib.types.bool;

        default = true;

        description = "Make the outer Gamescope window fullscreen; false uses a borderless window. The game's virtual resolution stays fixed in either mode.";
      };
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;

      default = { };

      example = {
        WINEESYNC = "1";
      };

      description = "Additional non-secret environment variables. Core wrapper, loader and Wine settings are reserved; values enter the Nix store.";
    };

    package = lib.mkOption {
      type = lib.types.package;

      default = pkgs.callPackage ./package.nix {
        inherit (cfg) prefix environment;

        winePackage = cfg.wine.package;

        inherit (cfg.wine) windowsVersion dllOverrides;

        wineDebug = cfg.wine.debug;

        wineDpi = cfg.wine.dpi;

        dxvk = cfg.dxvk.package;

        dxvkHud = cfg.dxvk.hud;

        dxvkConfig = cfg.dxvk.config;

        gamescopeEnable = cfg.gamescope.enable;

        gamescopeWidth = cfg.gamescope.width;

        gamescopeHeight = cfg.gamescope.height;

        gamescopeFullscreen = cfg.gamescope.fullscreen;
      };

      description = "Final configured launcher. Replacing this package bypasses the prefix/Wine/DXVK/environment options; the replacement owns those settings.";
    };
  };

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
