#!/bin/bash

# hotspot with fake iw, pkexec and notify-send: toggles on and off, a cancelled password prompt
# says nothing, and a hotspot that never starts is reported as failed. No real Wi-Fi is touched.
# usage: tests/hotspot.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/hotspot-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

mkdir "$work/bin"
cat >"$work/bin/iw" <<'SHIM'
#!/bin/sh
[ -e "$WORK/up" ] && printf 'Interface ap0\n\tssid My Net\n\ttype AP\n'
SHIM
cat >"$work/bin/pkexec" <<'SHIM'
#!/bin/sh
[ "$MODE" = cancel ] && exit 126
case "$*" in
*--stop*) rm "$WORK/up" ;;
*) [ "$MODE" = broken ] || touch "$WORK/up" ;;
esac
SHIM
# shellcheck disable=SC2016 # for the shim, not this shell
printf '#!/bin/sh\necho "$4" >>"$WORK/said"\n' >"$work/bin/notify-send"
printf '#!/bin/sh\n' >"$work/bin/sleep"
chmod +x "$work/bin/"*

run() { # <mode>: prints the exit code and the notification
  : >"$work/said"
  XDG_RUNTIME_DIR="$work" WORK="$work" MODE="$1" PATH="$work/bin:$PATH" bash "$repo/.local/bin/hotspot"
  echo "$? $(cut -d: -f1,2 "$work/said" | cut -c1-15)"
}

check "0 On: My Net" "$(run ok)" 'off turns on'
check "1 " "$(run cancel)" 'cancelled stop says nothing'
check yes "$(present "$work/up")" 'cancelled stop leaves it on'
check "0 Off" "$(run ok)" 'on turns off'
check "1 " "$(run cancel)" 'cancelled start says nothing'
check "1 Could not start" "$(run broken)" 'failed start is reported'

[ "$fails" = 0 ] && echo "ok: hotspot"
exit "$fails"
