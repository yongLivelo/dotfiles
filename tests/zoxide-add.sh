#!/bin/bash

# yazi's zoxide-add plugin: a folder you enter goes into zoxide, and one zoxide refuses (the search://
# view of yazi's `s`, a folder that is gone) prints nothing, since that would land on top of yazi's screen.
# usage: tests/zoxide-add.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
for tool in lua zoxide; do
  command -v "$tool" >/dev/null || {
    echo "skip: $tool not installed"
    exit 0
  }
done
work=$(mktemp -d "${TMPDIR:-/tmp}/zoxide-add-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"
export _ZO_DATA_DIR=$work/db # never the real one

enter() { # <folder>: runs the plugin's cd handler, prints what would land on yazi's screen
  lua - "$repo/.config/yazi/plugins/zoxide-add.yazi/main.lua" "$1" 2>&1 <<'LUA'
local plugin, cwd = arg[1], arg[2]
ya = { quote = function(s) return "'" .. s:gsub("'", "'\\''") .. "'" end }
cx = { active = { current = { cwd = cwd } } }
ps = { sub = function(_, handler) handler() end }
dofile(plugin).setup()
os.execute("sleep 0.5") -- the plugin runs zoxide in the background
LUA
}

mkdir "$work/it's here"
check '' "$(enter "$work/it's here")" 'entering a folder prints nothing'
check "$work/it's here" "$(zoxide query --list)" 'entering a folder adds it'
check '' "$(enter "search://hello/$work")" 'a search prints nothing'
check '' "$(enter "$work/gone")" 'a folder that is gone prints nothing'
check "$work/it's here" "$(zoxide query --list)" 'and neither is added'

[ "$fails" = 0 ] && echo "ok: zoxide-add"
exit "$fails"
