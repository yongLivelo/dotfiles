#!/bin/bash

# laptop-kbd against a fake /sys/class/input: on/off/toggle, bad args, missing keyboard,
# and refusing to turn it off with no other keyboard attached (udev's ID_INPUT_KEYBOARD, not the
# device name). pkexec and udevadm are shims, never real.
# usage: tests/laptop-kbd.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/laptop-kbd-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

mkdir -p "$work/bin" "$work/sys/input3" "$work/sys/input18"
printf '#!/bin/sh\nexec "$@"\n' >"$work/bin/pkexec"
# udevadm info -q property -p <dir>: prints <dir>/udev, our stand-in for udev's properties
cat >"$work/bin/udevadm" <<'SHIM'
#!/bin/bash
cat "${@: -1}/udev"
SHIM
chmod +x "$work/bin/pkexec" "$work/bin/udevadm"
echo "AT Translated Set 2 keyboard" >"$work/sys/input3/name"
echo ID_INPUT_KEYBOARD=1 >"$work/sys/input3/udev"
echo 0 >"$work/sys/input3/inhibited"
echo "LXDDZ 2.4G Wireless Device" >"$work/sys/input18/name" # a keyboard without "keyboard" in its name
printf 'ID_INPUT_KEY=1\nID_INPUT_KEYBOARD=1\n' >"$work/sys/input18/udev"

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
mkdir "$work/sys/input15"
echo "Dongle Keyboard" >"$work/sys/input15/name" # named like a keyboard, but udev says it is not one
echo ID_INPUT_MOUSE=1 >"$work/sys/input15/udev"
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
