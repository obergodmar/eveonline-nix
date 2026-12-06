#!/usr/bin/env bash

set -euo pipefail

mode=${1:-check}
mapfile -t nix_files < <(find . -path './.devenv' -prune -o -path './.direnv' -prune -o -path './.git' -prune -o -name '*.nix' -type f -print)
case "$mode" in
format)
  nixfmt "${nix_files[@]}"
  shfmt -i 2 -w scripts tests .envrc
  yamlfmt devenv.yaml
  prettier --write '*.md' 'docs/*.md'
  ;;
check)
  nixfmt --check "${nix_files[@]}"
  shfmt -i 2 -d scripts tests .envrc
  yamlfmt -lint devenv.yaml
  prettier --check '*.md' 'docs/*.md'
  ;;
*)
  echo 'Usage: quality.sh [format|check]' >&2
  exit 2
  ;;
esac
