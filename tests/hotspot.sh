#!/bin/bash
# shellcheck disable=SC2329 # eventually calls them by name

# hotspot with fake ip, iw, create_ap, pkexec, systemd-run, systemctl and notify-send: turning it
# on and off, the Wi-Fi going away and coming back (on another channel too), hours without Wi-Fi,
# a click while it's still starting, two clicks at once, on again right after off, a hotspot started
# or stopped in wihotspot-gui, one that dies, one that never starts, a cancelled password prompt, a
# machine without create_ap.conf, nothing left running after "Off", and what the widget in the
# Noctalia bar shows meanwhile. No real Wi-Fi is touched. Takes a few seconds: sleep runs 50 times
# faster.
# usage: tests/hotspot.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/hotspot-test.XXXXXX") || exit 1
trap 'reap; rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

mkdir "$work/bin"
# the hotspot shares net7, so a hard-coded wlan0 would show
printf 'SSID=My Net\nWIFI_IFACE=wifi7\nINTERNET_IFACE=net7\n' >"$work/create_ap.conf"

shim() { cat >"$work/bin/$1" && chmod +x "$work/bin/$1"; }
shim sleep <<'SHIM'
#!/bin/sh
exec /usr/bin/sleep "$(echo "$1" | awk '{ print $1 / 50 }')"
SHIM
shim notify-send <<'SHIM'
#!/bin/sh
echo "$4" >>"$WORK/said"
SHIM
shim ip <<'SHIM'
#!/bin/sh
# the default route through net7: gone without Wi-Fi, "linkdown" from the moment the signal is lost
[ "$*" = "route show default dev net7" ] || { echo "Cannot find device" >&2; exit 1; }
echo >>"$WORK/looks"
rm "$WORK/blip" 2>/dev/null || cat "$WORK/route"
SHIM
shim iw <<'SHIM'
#!/bin/sh
[ -e "$WORK/ap0" ] || { echo "command failed: No such device (-19)" >&2; exit 237; }
printf 'Interface ap0\n\tifindex 15\n\taddr 02:00:00:00:00:00\n'
cat "$WORK/ap0" # the ssid line, only while it broadcasts
printf '\ttype AP\n\tchannel 7 (2442 MHz), width: 20 MHz (no HT), center1: 2442 MHz\n'
SHIM
shim pkexec <<'SHIM'
#!/bin/sh
[ -e "$WORK/cancel" ] && exit 126
exec "$@"
SHIM
shim create_ap <<'SHIM'
#!/bin/bash
# Like the real one it runs until it's told to stop (exit 0) or hostapd dies (exit 1), follows the
# channel the Wi-Fi is on when it starts, and doesn't hear --stop before it has made ap0.
case "$*" in
--stop*)
  pid=$(cat "$WORK/registered" 2>/dev/null)
  case $2 in ap0 | wifi7 | "$pid") kill -USR1 "$pid" 2>/dev/null ;; esac
  exit 0
  ;;
*--daemon*) setsid "$0" --config x >>"$WORK/run/hotspot.log" 2>&1 & exit ;;
esac
cleanup() {
  trap '' USR1
  rm -f "$WORK/registered"
  : >"$WORK/ap0"
  sleep 1
  rm "$WORK/ap0"
  [ -e "$WORK/crash-wifi" ] && : >"$WORK/route"
  exit "$1"
}
trap 'cleanup 0' USR1
echo $$ >>"$WORK/pids"
echo "channel $(cat "$WORK/channel")$([ -e "$WORK/ap0" ] && echo ', a second one')" >>"$WORK/starts"
sleep 1
: >"$WORK/ap0"
echo $$ >"$WORK/registered"
sleep 2
[ -e "$WORK/broken" ] && { printf '\nError: Failed to run hostapd\n\nDoing cleanup.. done\n' >&2; cleanup 1; }
printf '\tssid My Net\n' >"$WORK/ap0"
until rm "$WORK/crash" 2>/dev/null; do sleep 1; done
cleanup 1
SHIM
# One user service, "hotspot": a second start is refused while it's there, its folder goes when it
# ends, and stop waits for that. With "leftover", a "sleep" of create_ap outlives the service, as it
# does for up to a second: systemd still has the dead service, "stops" it happily and refuses a new
# one. Checked against the real systemd-run and create_ap.
shim systemd-run <<'SHIM'
#!/bin/bash
mkdir "$WORK/unit" 2>/dev/null || {
  echo "Unit hotspot.service was already loaded" >&2
  [ -e "$WORK/unit/dead" ] && rm -r "$WORK/unit" # the leftover ends now
  exit 1
}
while [[ $1 = -* ]]; do [ "$1" = -p ] && shift; shift; done
mkdir "$XDG_RUNTIME_DIR/hotspot"
export RUNTIME_DIRECTORY=$XDG_RUNTIME_DIR/hotspot
{
  setsid "$@" &
  echo $! >"$WORK/unit/pid"
  wait
  rm -r "$RUNTIME_DIRECTORY"
  if [ -e "$WORK/leftover" ]; then : >"$WORK/unit/dead"; else rm -r "$WORK/unit"; fi
} </dev/null >"$WORK/journal" 2>&1 &
SHIM
shim systemctl <<'SHIM'
#!/bin/bash
[ "$*" = "--user stop hotspot" ] || exit 1
[ -e "$WORK/unit" ] || { echo "Unit hotspot.service not loaded." >&2; exit 5; }
until pid=$(cat "$WORK/unit/pid" 2>/dev/null) || [ ! -e "$WORK/unit" ]; do sleep 1; done
kill "$pid" 2>/dev/null # once, like systemd
while [ -e "$WORK/unit" ] && [ ! -e "$WORK/unit/dead" ]; do sleep 1; done
SHIM

# The bar's widget, run once by Neovim's Lua with the few Noctalia functions it uses
cat >"$work/bar.lua" <<'LUA'
local work, icon, color, visible = os.getenv("WORK"), "", "", true
local function read(path)
  local f = io.open(path)
  return f and f:read("a"), f and f:close()
end
noctalia = {
  setUpdateInterval = function() end,
  getenv = os.getenv,
  readFile = function(path)
    assert(path == "/sys/class/net/ap0/operstate", path)
    local ap0 = read(work .. "/ap0")
    return ap0 and (ap0:find("ssid") and "up\n" or "down\n") or nil
  end,
  fileExists = function(path)
    return vim.uv.fs_stat((path:gsub("^/sys/class/net/", work .. "/"))) ~= nil
  end,
}
barWidget = {
  setGlyph = function(name) icon = name end,
  setGlyphColor = function(role) color = role end,
  setTooltip = function() end,
  setVisible = function(on) visible = on end,
}
dofile(arg[1])
io.write(visible and icon .. " " .. color or "")
LUA
bar() { XDG_RUNTIME_DIR="$work/run" WORK="$work" nvim -l "$work/bar.lua" "$repo/.local/share/noctalia/plugins/hotspot/widget.luau" 2>&1; }

click() {
  XDG_RUNTIME_DIR="$work/run" HOTSPOT_CONF="$work/create_ap.conf" WORK="$work" PATH="$work/bin:$PATH" \
    bash "$repo/.local/bin/hotspot" 2>"$work/stderr"
}
gui() { WORK="$work" PATH="$work/bin:$PATH" setsid "$work/bin/create_ap" "$@" >/dev/null 2>&1 & } # wihotspot-gui's part
wifi() { # <channel>, or nothing when it's gone
  [ -z "${1:-}" ] || echo "$1" >"$work/channel"
  echo ${1:+"default via 10.0.0.1 proto dhcp src 10.0.0.2 metric 600"} | grep . >"$work/route"
}
said() { paste -sd'|' "$work/said" 2>/dev/null; }
starts() { paste -sd'|' "$work/starts" 2>/dev/null; }
on() { grep -q ssid "$work/ap0" 2>/dev/null; }
turn_on() {
  click
  eventually 'turning it on' on
  eventually 'on is said' test -s "$work/said"
}
gone() { [ ! -e "$work/ap0" ]; }
eventually() { # <what> <command...>: up to 5 seconds
  for _ in {1..250}; do "${@:2}" && return; /usr/bin/sleep 0.02; done
  check 'in time' 'too late' "$1"
}
looked() { [ "$(wc -l <"$work/looks")" -ge "$1" ]; }
after_looks() { # <n>: it has looked at the Wi-Fi n more times
  touch "$work/looks"
  eventually "looks at the Wi-Fi" looked $(($(wc -l <"$work/looks") + $1))
}
running() { # what is still there: the service, its folder, ap0, create_ap
  local pid
  [ -e "$work/unit" ] && echo -n "service "
  [ -e "$work/run/hotspot" ] && echo -n "folder "
  [ -e "$work/ap0" ] && echo -n "ap0 "
  while read -r pid; do [ -e "/proc/$pid" ] && echo -n "create_ap "; done < <(cat "$work/pids" 2>/dev/null)
}
reap() {
  # shellcheck disable=SC2046 # one word per pid
  kill -9 $(cat "$work/unit/pid" "$work/pids" 2>/dev/null) 2>/dev/null
  rm -rf "${work:?}"/{unit,run,ap0,said,starts,looks,pids,registered,blip,cancel,broken,crash,crash-wifi,leftover}
}
scene=
fresh() { # <scene>: the hotspot is off and the Wi-Fi is on channel 7, and the scene before left nothing
  check "" "$(running)" "$scene: nothing is left after it"
  scene=$1
  reap
  mkdir "$work/run"
  wifi 7
}

fresh 'on and off'
check "" "$(bar)" 'the bar shows nothing while it is off'
turn_on
check "On: My Net" "$(said)" 'on is said'
check "access-point primary" "$(bar)" 'the bar shows that it is on'
click
check 0 "$?" 'turning it off'
check "" "$(bar)" 'the bar shows that it is off'
check "On: My Net|Off" "$(said)" 'off is said'
check "channel 7" "$(starts)" 'one start'

fresh 'the Wi-Fi goes and comes back'
turn_on
wifi 7 && sed -i 's/$/ linkdown/' "$work/route" # out of range: the route is still there
eventually 'a lost signal turns it off' gone
wifi # and then the route goes too
eventually 'it waits for the Wi-Fi' test -e "$work/run/hotspot/waiting"
check "access-point-off error" "$(bar)" 'the bar shows that it waits for the Wi-Fi'
after_looks 40
check "channel 7" "$(starts)" 'no restarts without Wi-Fi'
wifi 11
eventually 'it comes back by itself' on
check "channel 7|channel 11" "$(starts)" 'on the new channel, once'
check "access-point primary" "$(bar)" 'the bar shows that it is on again'
after_looks 5
check "On: My Net" "$(said)" 'repairs itself without a word'
click

fresh 'a drop of a moment'
turn_on
touch "$work/blip"
after_looks 20
check "channel 7" "$(starts)" 'a drop of a moment leaves it alone'
click

fresh 'on without Wi-Fi'
wifi
click
eventually 'it says it waits' test -s "$work/said"
check "Waiting for net7 to connect" "$(said)" 'it says it waits'
after_looks 20
check "" "$(starts)" 'no start without Wi-Fi'
wifi 3
eventually 'on when the Wi-Fi is there' on
eventually 'on is said' grep -qs On "$work/said"
click
check "Waiting for net7 to connect|On: My Net|Off" "$(said)" 'waiting, on, off'

fresh 'off while it waits'
wifi
click
after_looks 3
click
check "Off" "$(tail -n 1 "$work/said")" 'off while it waits'
check "" "$(starts)" 'and it never started'

fresh 'a click while it starts'
click
eventually 'it starts' test -s "$work/starts"
check "loader-2 on_surface" "$(bar)" 'the bar shows that it is starting'
click
check "Off" "$(said)" 'a click while it starts turns it off'

fresh 'two clicks at once'
click & click
wait $!
eventually 'turning it on' on
check "channel 7" "$(starts)" 'two clicks at once make one hotspot'
click

fresh 'on again right after off'
turn_on
touch "$work/leftover"
click
rm "$work/leftover" "$work/said"
turn_on
check "On: My Net" "$(said)" 'a click right after off turns it on again'
click

fresh 'hostapd dies'
turn_on
touch "$work/crash"
eventually 'it died' gone
eventually 'it is back' on
check "channel 7|channel 7" "$(starts)" 'one new start'
click

fresh 'the Wi-Fi takes it along, again and again'
turn_on
touch "$work/crash-wifi"
for _ in 1 2 3 4; do
  touch "$work/crash"
  eventually 'it waits' test -e "$work/run/hotspot/waiting"
  wifi 7
  eventually 'it is back' on
done
check "On: My Net" "$(said)" 'that is no reason to give up'
click

fresh 'it never starts'
touch "$work/broken"
click
eventually 'gives up' test -s "$work/said"
eventually 'the service ends' test ! -e "$work/unit"
check "Could not start: Error: Failed to run hostapd. See $work/run/hotspot.log" "$(said)" 'a failed start says why'
check "channel 7|channel 7|channel 7" "$(starts)" 'after three tries'
check "" "$(bar)" 'the bar shows that it is off'

fresh 'started in wihotspot-gui'
gui --config x
eventually 'the other one is on' on
check "access-point primary" "$(bar)" 'the bar shows a hotspot of wihotspot-gui too'
click
check "0 Off" "$? $(said)" 'a hotspot of wihotspot-gui is turned off'

fresh 'stopped in wihotspot-gui'
turn_on
gui --stop wifi7
eventually 'the service ends' test ! -e "$work/unit"
check "On: My Net" "$(said)" 'stopped elsewhere it says nothing'
check "" "$(bar)" 'and the bar shows that it is off'
check "channel 7" "$(starts)" 'and stays off'

fresh 'started in wihotspot-gui while it waits'
wifi
click
after_looks 3
gui --config x
eventually 'the other one is on' on
wifi 7
eventually 'the service ends' test ! -e "$work/unit"
check "channel 7" "$(starts)" 'no second hotspot'
click

fresh 'cancelled password prompt'
touch "$work/cancel"
click
eventually 'a cancelled start ends' test ! -e "$work/unit"
check "" "$(said)$(running)" 'a cancelled start says and leaves nothing'
rm "$work/cancel"
turn_on
touch "$work/cancel"
click
check 1 "$?" 'a cancelled stop'
check "On: My Net" "$(said)" 'a cancelled stop says nothing'
check yes "$(on && echo yes)" 'and leaves it on'
rm "$work/cancel"
click

fresh 'not set up yet'
mv "$work/create_ap.conf" "$work/later.conf"
click
eventually 'the service ends' test ! -e "$work/unit"
check "Not set up yet: no INTERNET_IFACE in $work/create_ap.conf" "$(said)" 'without the package it says so'
mv "$work/later.conf" "$work/create_ap.conf"

fresh end

[ "$fails" = 0 ] && echo "ok: hotspot"
exit "$fails"
