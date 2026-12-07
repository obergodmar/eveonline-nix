# EVE Online on NixOS

Official Windows launcher, pinned Wine/DXVK, persistent per-user prefix. x86_64-linux only.

Experimental: package and NixOS builds are checked, but login, gameplay and live
self-updates still need testing on a GPU-equipped desktop.

```sh
devenv shell -- eve-build

nix run .
```

The first run installs the pinned launcher. If the installer opens it automatically,
close that window once so initialization can finish. Select **DirectX 11** in the
launcher: this package supplies DXVK, not a DirectX 12 implementation.

- [Setup, updates, NixOS and Home Manager integration](docs/usage.md)
- [Development and verification](docs/development.md)
