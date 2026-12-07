# Usage

```sh
nix run .

nix run . -- --install

nix run . -- --winecfg
```

Run from a graphical desktop session, as your regular user. The host needs working
Vulkan drivers (including 32-bit drivers) and X11/XWayland. Native Wayland and
non-NixOS distributions are not validated.

## NixOS configuration

Add this flake as an input:

```nix
{
  inputs.eve-online = {
    url = "github:obergodmar/eveonline-nix/master";

    inputs.nixpkgs.follows = "nixpkgs";
  };
}
```

Include `inputs.eve-online.nixosModules.default` in the host's modules list. Then:

```nix
{ lib, pkgs, ... }:
{
  services.eve-online = {
    enable = true;

    # Optional: null keeps the per-user default.
    prefix = "~/Games/eve-online";

    # Optional: requires graphical-session.target support from the desktop.
    autoStart = false;

    wine = {
      package = pkgs.wineWow64Packages.stagingFull;

      windowsVersion = "win10";

      dpi = "auto";

      debug = "-all";

      dllOverrides."winemenubuilder.exe" = "";
    };

    dxvk = {
      package = pkgs.dxvk;

      hud = "fps,frametimes";

      config = ''
        dxgi.maxFrameRate = 144
      '';
    };

    environment = {
      # Optional Wine-specific tuning; support depends on the selected Wine.
      WINEESYNC = "1";
    };
  };

  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "eve-online";
}
```

Only `enable = true` is required. The module installs a desktop entry, enables
64/32-bit graphics libraries and defines a **user** systemd service. GPU selection
and NVIDIA/AMD/Intel drivers remain host configuration. No root game service runs.

| Option under `services.eve-online` | Default                         | Meaning                                                                     |
| ---------------------------------- | ------------------------------- | --------------------------------------------------------------------------- |
| `prefix`                           | `null`                          | Absolute path or `~/…`; null selects the XDG default                        |
| `autoStart`                        | `false`                         | Start with the desktop's graphical session                                  |
| `wine.package`                     | `wineWow64Packages.stagingFull` | Wine with an embedded Mono MSI                                              |
| `wine.windowsVersion`              | `"win10"`                       | `win10` or `win11`; applied on runtime maintenance                          |
| `wine.dpi`                         | `"auto"`                        | Primary KDE output scale, explicit DPI (96–480), or null to leave unmanaged |
| `wine.debug`                       | `"-all"`                        | Default `WINEDEBUG`                                                         |
| `wine.dllOverrides`                | `{ }`                           | Extra DLL entries; values `n`, `b`, `n,b`, `b,n`, or empty                  |
| `dxvk.package`                     | `pkgs.dxvk`                     | DXVK with `dxvk32`/`dxvk64` outputs                                         |
| `dxvk.hud`                         | `null`                          | Optional DXVK HUD                                                           |
| `dxvk.config`                      | `""`                            | Immutable DXVK configuration text                                           |
| `environment`                      | `{ }`                           | Extra non-secret process environment                                        |
| `package`                          | Configured wrapper              | Replacing it bypasses the other runtime options                             |

Old `programs.eve-online.enable` and `programs.eve-online.package` remain aliases.

Environment names must be shell identifiers. Core paths, loader variables,
`WINEPREFIX`, `WINEARCH`, managed Wine/DXVK settings and `EVE_*` names are reserved.
DXVK's `d3d9`, `d3d11`, `dxgi` and bootstrap `mscoree`/`mshtml` DLL overrides are
reserved too. Configuration values enter the Nix store: do not put secrets there.

To customize `nix run` without a NixOS module, use the same package arguments via
`packages.x86_64-linux.default.override`, for example `prefix`, `winePackage`,
`windowsVersion`, `wineDebug`, `wineDpi`, `dllOverrides`, `dxvkHud`, `dxvkConfig`, `environment`.
The module maps its nested options to these package arguments.

## Prefix and state

The default prefix is `${XDG_DATA_HOME:-$HOME/.local/share}/eve-online/prefix`.
`EVE_ONLINE_HOME` changes the default parent directory. Prefix selection order is:

1. Explicit runtime `EVE_ONLINE_PREFIX`.

2. Declarative `services.eve-online.prefix`.

3. The default prefix.

`~/` is expanded against the launching user's home. Other relative paths are
rejected; shell variables and commands in paths are never evaluated. Use a
per-user prefix. An absolute path in a system-wide module is shared by all users
who choose to launch it, so it must not point different users to the same prefix.

The prefix contains the launcher, downloaded game, accounts and settings.
Management markers and the lock live in `<prefix>/.eve-online/`. Symlink aliases
resolve to one prefix and one lock. Markers from the original default layout are
imported without moving game files. Changing `prefix` selects another installation;
it does not automatically move or delete an old one.

A runtime `WINEDEBUG` overrides `wine.debug`. The wrapper always chooses its own
prefix rather than using an inherited `WINEPREFIX` or `~/.wine`.

## User service

Launch from the desktop entry or terminal by default. Alternatively, in an active
graphical session whose environment is available to the systemd user manager:

```sh
systemctl --user start eve-online

systemctl --user status eve-online

journalctl --user -u eve-online

systemctl --user stop eve-online
```

`autoStart = true` connects the service to `graphical-session.target`. It does not
configure a desktop or enable lingering. Stopping the service terminates its Wine
process group, including any running game: close the game normally first. Do not
start the desktop entry and service simultaneously for the same prefix.

## Updates and recovery

1. Find a versioned Windows Setup.exe on the official EVE CDN.

2. Obtain its hash: `devenv shell -- eve-prefetch 'https://launcher.ccpgames.com/…/eve-online-VERSION+Setup.exe'`.

3. Change `version`, `url`, and `hash` in `nix/launcher-source.nix`.

4. Run `devenv shell -- eve-check`, `devenv shell -- eve-build`, and `devenv shell -- eve-module-build`.

5. Close EVE and start the new package. It applies the changed installer once;
   failed installations are retried on the next launch.

Wine, DXVK or Windows-version changes trigger prefix maintenance on the next run.
Markers are written only after their steps succeed. The official launcher manages
subsequent online launcher/game updates through Squirrel's `Update.exe`.

Back up the complete prefix while all its Wine processes are stopped. Nix rollback
only restores the wrapper/runtime/bootstrap installer; it cannot undo upstream
updates or Wine-prefix migrations. Switching to an older bootstrap can reinstall
an older launcher. Restore a backup or select a fresh prefix when recovery is needed.

## Desktop scaling

By default, the wrapper reads KDE output configuration with `kscreen-doctor` at
startup and sets Wine's `HKCU\Control Panel\Desktop\LogPixels` to the primary
enabled output scale multiplied by 96 (rounded). For example, 165% becomes 158 DPI.
Detection has a five-second timeout; unavailable or invalid output information
leaves the existing prefix DPI unchanged. A new Wine prefix normally uses 96 DPI.

For other desktops or a fixed size, set `services.eve-online.wine.dpi = 158;`.
Use `192` for 200%, `96` for 100%, or `null` to manage DPI yourself with `--winecfg`.
Null does not undo a previously applied DPI value.

Close the launcher and game normally, then start the updated wrapper. DPI changes
do not reinstall the launcher or recreate the prefix. The selected DPI applies
to the entire prefix and is sampled at startup, not when moving between monitors.
The game's own UI scaling remains an in-game setting; verify it separately.

For a user service, the desktop must import its display environment into the
systemd user manager, including `WAYLAND_DISPLAY` on Plasma Wayland.
The selected DPI (or detection failure) appears in the service journal.

## Fixed virtual screen (Gamescope)

For mixed-DPI desktops where fullscreen or Alt+Tab restores an oversized game
resolution, opt into a nested Gamescope session:

```nix
services.eve-online.gamescope = {
  enable = true;

  width = 2560;

  height = 1440;

  fullscreen = true;
};
```

To try the 2560×1440 fullscreen variant directly from this checkout:

```sh
nix run .#eve-online-gamescope
```

Close the game and launcher normally before starting the updated package. The
launcher and its game clients share an isolated XWayland display. Gamescope's
`-w`/`-h` fix the resolution visible to the game; the outer window can change size
without adopting KDE's global XWayland resolution. Select 2560×1440 in EVE on the
first launch, then test Alt+Tab. Use 1920×1080 for a lower rendering workload.

This mode is disabled by default. `fullscreen = false` opens a borderless outer
window. Super+F toggles Gamescope fullscreen. No desktop-wide scaling settings
are changed and no new Wine prefix is created. Close all game clients and the
launcher to end the session; stopping the user service terminates them together.

Wine DPI still controls UI size, separately from the fixed screen resolution.
For predictable UI size inside the virtual screen, set `wine.dpi = 144;` (150%)
or another explicit value. Auto detection inside the nested desktop may be
unavailable, in which case the existing prefix DPI is retained.

Gamescope requires working host Vulkan drivers. It isolates display geometry;
it does not guarantee higher FPS. Logs share the EVE user service journal.

Package override arguments are `gamescopeEnable`, `gamescopeWidth`,
`gamescopeHeight`, and `gamescopeFullscreen`. The `gamescope` argument can replace
the compositor package. `--help` works without starting a compositor.

See the [upstream Gamescope documentation](https://github.com/ValveSoftware/gamescope#options).

## Home Manager

The flake exports `homeManagerModules.default` and `homeManagerModules.eve-online`
(also available as `homeModules.default` and `homeModules.eve-online`). Import it
into the intended user's Home Manager configuration:

```nix
{
  imports = [ inputs.eve-online.homeManagerModules.default ];
  services.eve-online = {
    enable = true;
    autoStart = false;
    # Omit to keep the existing per-user runtime default.
    # prefix = "/games/eve-online";
  };
}
```

Both modules share the same `services.eve-online` options and package builder.
The `programs.eve-online.enable` and `.package` aliases work in both. The Home
Manager module installs the launcher and desktop entry for that user and defines
`systemctl --user start eve-online`; it does not change system graphics drivers.
On NixOS, keep `hardware.graphics.enable` and `hardware.graphics.enable32Bit`
enabled separately. A desktop session with an imported display environment is
required for the user service, as with the NixOS module.

### Moving from the NixOS module

- Stop `systemctl --user stop eve-online` and close any manually launched clients.
- Remove or disable the NixOS EVE module and enable the Home Manager module in
  the same system change. Do not have both modules manage `eve-online.service`.
- Preserve an explicit `prefix` exactly. For the existing default prefix, keep
  `prefix = null` (or omit it), use the same user/home and retain any runtime
  `EVE_ONLINE_PREFIX`, `EVE_ONLINE_HOME` or `XDG_DATA_HOME` overrides.
- The default remains `$XDG_DATA_HOME/eve-online/prefix`, falling back to
  `~/.local/share/eve-online/prefix`. Activation does not copy, delete, initialize
  or relocate the prefix. The launcher retains the existing prefix lock/markers.
- For a path outside the home directory, create it with appropriate ownership
  on the system side. Home Manager does not take ownership of `/games`.

This change only adds the module interface; consumers must update their pinned
input and migrate their host configurations separately after review.
