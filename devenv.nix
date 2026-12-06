{ pkgs, ... }:
{
  packages = with pkgs; [
    nixfmt
    statix
    deadnix
    shellcheck
    shfmt
    yamlfmt
    prettier
    jq
    curl
    p7zip
    xvfb-run
  ];

  scripts = {
    eve-format.exec = "bash scripts/quality.sh format";

    eve-format-check.exec = "bash scripts/quality.sh check";

    eve-lint.exec = "statix check . && deadnix --fail . && shellcheck scripts/*.sh tests/*.sh";

    eve-test.exec = "bash tests/runtime.sh";

    eve-eval.exec = "nix flake check path:. --no-build";

    eve-check.exec = "eve-format-check && eve-lint && eve-test && eve-eval";

    eve-build.exec = ''nix build -L path:.#eve-online "$@"'';

    eve-module-build.exec = ''nix build -L path:.#checks.x86_64-linux.nixos-system "$@"'';

    eve-prefetch.exec = ''nix store prefetch-file --json "$@"'';
  };
}
