#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cd "$repo_dir"

install_packages=0
for arg in "$@"; do
  case "$arg" in
    --packages) install_packages=1 ;;
    -h|--help)
      printf 'usage: ./bootstrap.sh [--packages]\n'
      printf '  --packages  install missing native and AUR packages first\n'
      exit 0
      ;;
    *)
      printf 'unknown option: %s\n' "$arg" >&2
      exit 2
      ;;
  esac
done

if [ "$install_packages" -eq 1 ]; then
  if [ -f packages/native.txt ]; then
    sudo pacman -S --needed --noconfirm - < packages/native.txt
  fi
  if [ -f packages/aur.txt ] && command -v yay >/dev/null 2>&1; then
    yay -S --needed --noconfirm - < packages/aur.txt
  fi
fi

git config core.hooksPath .githooks
stow --no-folding --restow .
