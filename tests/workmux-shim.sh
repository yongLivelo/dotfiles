#!/bin/bash

# .config/nvim/agent-bin/workmux, the workmux first on PATH for agents Neovim starts: status calls
# (set-window-status, register-agent) do nothing, anything else reaches the real workmux with its
# arguments, also when the shim's folder is on PATH twice or through a symlink (stow).
# usage: tests/workmux-shim.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/workmux-shim-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"
mkdir -p "$work/real"
ln -s "$repo/.config/nvim/agent-bin" "$work/linked"
printf '#!/bin/sh\necho "real: $*" >>"%s/log"\n' "$work" >"$work/real/workmux"
chmod +x "$work/real/workmux"
shim="$repo/.config/nvim/agent-bin/workmux"
path="$work/linked:$repo/.config/nvim/agent-bin:$work/real:/usr/bin:/bin"

PATH=$path "$shim" set-window-status working
PATH=$path "$shim" register-agent
check "" "$(cat "$work/log" 2>/dev/null)" 'status calls do nothing'
PATH=$path "$shim" add "my branch"
check "real: add my branch" "$(cat "$work/log")" 'other commands reach the real workmux'
PATH="$work/linked:/usr/bin:/bin" "$shim" list 2>/dev/null
check "127" "$?" 'no real workmux: exits 127 instead of calling itself'

[ "$fails" = 0 ] && echo "ok: workmux shim"
exit "$fails"
