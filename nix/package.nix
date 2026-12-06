{
  lib,
  fetchurl,
  writeShellApplication,
  symlinkJoin,
  makeDesktopItem,
  coreutils,
  util-linux,
  kdePackages,
  jq,
  wineWow64Packages,
  dxvk,
  winePackage ? wineWow64Packages.stagingFull,
  launcherSource ? import ./launcher-source.nix,
  prefix ? null,
  windowsVersion ? "win10",
  wineDebug ? "-all",
  wineDpi ? "auto",
  dllOverrides ? { },
  dxvkHud ? null,
  dxvkConfig ? "",
  environment ? { },
  writeText,
}:
assert prefix == null || lib.hasPrefix "/" prefix || lib.hasPrefix "~/" prefix;

assert
  wineDpi == null || wineDpi == "auto" || (builtins.isInt wineDpi && wineDpi >= 96 && wineDpi <= 480);

assert builtins.elem windowsVersion [
  "win10"
  "win11"
];

assert lib.all (
  name:
  builtins.match "[a-zA-Z_][a-zA-Z0-9_]*" name != null
  && !(builtins.elem name [
    "HOME"
    "PATH"
    "WINEPREFIX"
    "WINEARCH"
    "WINEDEBUG"
    "WINEDLLOVERRIDES"
    "WINELOADER"
    "WINESERVER"
    "DXVK_HUD"
    "DXVK_CONFIG_FILE"
  ])
  && !(lib.hasPrefix "EVE_" name)
) (builtins.attrNames environment);

assert lib.all (
  name:
  builtins.match "[a-zA-Z0-9_.-]+" name != null
  && !(builtins.elem (lib.toLower name) [
    "mscoree"
    "mshtml"
    "dxgi"
    "d3d11"
    "d3d9"
    "mscoree.dll"
    "mshtml.dll"
    "dxgi.dll"
    "d3d11.dll"
    "d3d9.dll"
  ])
  && builtins.elem dllOverrides.${name} [
    ""
    "n"
    "b"
    "n,b"
    "b,n"
  ]
) (builtins.attrNames dllOverrides);

let
  installer = fetchurl {
    inherit (launcherSource) url hash;

    name = "eve-online-${launcherSource.version}-Setup.exe";
  };

  script = writeShellApplication {
    name = "eve-online";

    runtimeInputs = [
      coreutils
      util-linux
      jq
    ];

    text =
      lib.concatStringsSep "\n" (
        lib.mapAttrsToList
          (
            name: value:
            # Configuration is literal data; only the wrapper expands a leading ~/.
            "# shellcheck disable=SC2016,SC2088\nexport ${name}=${lib.escapeShellArg value}"
          )
          (
            environment
            // {
              EVE_DEFAULT_PREFIX = if prefix == null then "" else prefix;

              EVE_WINE_DEBUG = wineDebug;

              EVE_WINE_DPI = if wineDpi == null then "" else toString wineDpi;

              EVE_DLL_OVERRIDES = lib.concatStringsSep ";" (
                lib.mapAttrsToList (name: value: "${name}=${value}") dllOverrides
              );

              EVE_WINDOWS_VERSION = windowsVersion;

            }
            // lib.optionalAttrs (dxvkHud != null) { DXVK_HUD = dxvkHud; }
            // lib.optionalAttrs (dxvkConfig != "") {
              DXVK_CONFIG_FILE = toString (writeText "eve-dxvk.conf" dxvkConfig);
            }
          )
      )
      + "\n"
      +
        lib.replaceStrings
          [
            "@kscreen@"
            "@wine@"
            "@wineserver@"
            "@wineboot@"
            "@winepath@"
            "@installer@"
            "@dxvk32@"
            "@dxvk64@"
            "@monoDir@"
            "@runtimeId@"
          ]
          [
            "${kdePackages.libkscreen}/bin/kscreen-doctor"
            "${winePackage}/bin/wine"
            "${winePackage}/bin/wineserver"
            "${winePackage}/bin/wineboot"
            "${winePackage}/bin/winepath"
            "${installer}"
            "${dxvk.dxvk32}"
            "${dxvk.dxvk64}"
            "${winePackage}/share/wine/mono"
            "${winePackage}:${dxvk}:${windowsVersion}"
          ]
          (builtins.readFile ../scripts/eve-online.sh);
  };

  desktop = makeDesktopItem {
    name = "eve-online";

    desktopName = "EVE Online";

    exec = "eve-online";

    categories = [ "Game" ];

    comment = "Official EVE Online launcher (Wine)";
  };
in
symlinkJoin {
  name = "eve-online-${launcherSource.version}";

  paths = [
    script
    desktop
  ];

  passthru = {
    inherit installer;

    wine = winePackage;
  };

  meta = {
    description = "Official EVE Online launcher in a managed Wine prefix";

    homepage = "https://www.eveonline.com/";

    license = lib.licenses.unfree;

    platforms = [ "x86_64-linux" ];

    mainProgram = "eve-online";
  };
}
