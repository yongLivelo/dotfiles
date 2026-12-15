#!/bin/bash

# laptop-kbd against a fake /sys/class/input: on/off/toggle, bad args, missing keyboard,
# and refusing to turn it off with no other keyboard attached. pkexec is a shim, never real.
# usage: tests/laptop-kbd.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/laptop-kbd-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

mkdir -p "$work/bin" "$work/sys/input3" "$work/sys/input18"
printf '#!/bin/sh\nexec "$@"\n' >"$work/bin/pkexec"
chmod +x "$work/bin/pkexec"
echo "AT Translated Set 2 keyboard" >"$work/sys/input3/name"
echo 0 >"$work/sys/input3/inhibited"
echo "Wireless 2.4G Dongle Keyboard" >"$work/sys/input18/name"

run() { PATH="$work/bin:$PATH" LAPTOP_KBD_SYSFS="$work/sys" bash "$repo/.local/bin/laptop-kbd" "$@" 2>&1; }
state() { cat "$work/sys/input3/inhibited"; }

check "laptop keyboard off: to turn it back on, use another keyboard or restart" "$(run)" 'toggle from on says off'
check 1 "$(state)" 'toggle from on inhibits'
check "laptop keyboard on" "$(run)" 'toggle from off says on'
check 0 "$(state)" 'toggle from off uninhibits'
run off >/dev/null
check 1 "$(state)" 'off inhibits'
run off >/dev/null
check 1 "$(state)" 'off twice stays off'
run on >/dev/null
check 0 "$(state)" 'on uninhibits'

run bogus >/dev/null
check 2 "$?" 'bad argument exits 2'
check 0 "$(state)" 'bad argument changes nothing'

rm -r "$work/sys/input18"
run off >/dev/null
check 1 "$?" 'off with no other keyboard fails'
check 0 "$(state)" 'off with no other keyboard leaves it on'

echo 1 >"$work/sys/input3/inhibited"
run on >/dev/null
check 0 "$(state)" 'on works with no other keyboard'

rm -r "$work/sys/input3"
run >/dev/null
check 1 "$?" 'missing laptop keyboard exits 1'

[ "$fails" = 0 ] && echo "ok: laptop-kbd"
exit "$fails"
