# Development

```sh
direnv allow

# Or run each command with: devenv shell -- COMMAND
```

| Command                          | Purpose                                                 |
| -------------------------------- | ------------------------------------------------------- |
| `eve-format`                     | Format Nix, shell, YAML and Markdown                    |
| `eve-format-check`               | Non-mutating formatting check                           |
| `eve-lint`                       | Statix, deadnix and ShellCheck                          |
| `eve-test`                       | Hermetic lifecycle tests using mock Wine commands       |
| `eve-eval`                       | Evaluate packages, NixOS and Home Manager checks        |
| `eve-check`                      | Formatting, lint, tests and evaluation                  |
| `eve-build [Nix options]`        | Build the real launcher package                         |
| `eve-module-build [Nix options]` | Build a standalone NixOS system with the module enabled |
| `eve-prefetch URL`               | Download a candidate installer and print its hash       |

`flake.lock` pins the application package set; `devenv.lock` pins development tools.
Update them deliberately with `devenv shell -- nix flake update path:.` and
`devenv update`, respectively. No secondary shell toolchain is maintained.

The module build is an isolated configuration, not a deployment. It does not touch
an infrastructure checkout, SSH, host activation or user Wine data. A real host
build should use the explicitly selected infrastructure checkout's existing
`nix-host-build HOST` command after adding the module there. No host is selected
implicitly. Sources must be added to Git when using ordinary Git-backed flake URLs;
`path:.` also works in a workspace without Git metadata.

Lifecycle tests cover failed installation retry, reuse, changed installer,
preservation of data, custom prefixes, home-relative paths, symlink locking and
legacy marker import. They do not prove compatibility
with the actual Windows launcher. GUI acceptance additionally needs a fresh prefix,
installation, login, game download, DirectX 11 launch, self-update and restart on a
GPU-equipped desktop. Do not equate evaluation or system builds with this test.

## Additional checks

```sh
devenv shell -- nix build path:.#checks.x86_64-linux.runtime path:.#checks.x86_64-linux.module-contract path:.#checks.x86_64-linux.home-module-contract --no-link

# On a machine with KVM:
devenv shell -- nix build -L path:.#checks.x86_64-linux.nixos-vm --no-link
```

The VM test checks the installed desktop entry, command, root guard and graphics
paths after boot. It does not sign in or download the game. The module contract
also checks disabled defaults, aliases, package replacement, user-service
autostart, configured wrapper values and rejected reserved settings.

The Home Manager contract builds an activation package and user unit, checks
disabled/alias/autostart behavior, and compares the default launcher package and
service settings with NixOS to guard prefix compatibility. Home Manager is pinned
only for these checks; exported modules use the consumer's module system.
