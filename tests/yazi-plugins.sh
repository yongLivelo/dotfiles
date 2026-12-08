#!/bin/bash
# yazi local plugin self-checks (action-history, sys-clipboard paste).
set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
if ! command -v lua >/dev/null 2>&1; then
  echo "skip: lua not installed"
  exit 0
fi
lua "$repo/tests/yazi_action_history.lua" || exit 1
lua "$repo/tests/yazi_sys_clipboard.lua"
