#!/bin/bash

# photopea on its own port, with a fake window and fake Chrome, notify-send and systemctl: the tools
# reach the open window, websites are refused, a dropped window is waited for instead of opening a second
# one, one window opens when there is none, and the menu entry opens, refuses a second window, or says
# it can't start. Needs photopea-mcp-server installed (README §5 "AI agents", step 5). Takes about 25
# seconds: it waits out the time a dropped window gets to come back, twice.
# usage: tests/photopea.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/photopea-test.XXXXXX") || exit 1
trap 'kill $(jobs -p) 2>/dev/null; rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

export PHOTOPEA_PORT=4197 WORK=$work PATH="$work/bin:$PATH"
url=http://127.0.0.1:$PHOTOPEA_PORT
mkdir "$work/bin"
for name in google-chrome-stable notify-send systemctl; do
  # shellcheck disable=SC2016 # expanded by the shim
  printf '#!/bin/sh\necho "$*" >>"$WORK/%s"\n' "$name" >"$work/bin/$name"
  chmod +x "$work/bin/$name"
done
lines() { cat "$work/$1" 2>/dev/null | wc -l; }
wait_for() { # <expected> <command...>: up to 5 s
  local want=$1
  shift
  for _ in {1..50}; do
    [ "$("$@")" = "$want" ] && return
    sleep 0.1
  done
}
# shellcheck disable=SC2329 # wait_for calls it by name
status() { curl -s "$url/status"; }
serve() {
  "$repo/.local/bin/photopea" serve >>"$work/log" 2>&1 &
  server=$!
  wait_for closed status
}
window() { # a page like Photopea's: answers every script with its own name
  node --input-type=module - "$PHOTOPEA_PORT" "$1" <<'JS' &
import { homedir } from 'node:os'
const [port, name] = process.argv.slice(2)
const { WebSocket } = await import(`${homedir()}/.local/share/photopea-mcp/node_modules/ws/wrapper.mjs`)
const ws = new WebSocket(`ws://127.0.0.1:${port}`, { origin: `http://127.0.0.1:${port}` })
ws.on('open', () => ws.send('{"type":"status","status":"ready"}'))
ws.on('message', m => {
  const { id, type } = JSON.parse(m)
  if (type === 'execute') ws.send(JSON.stringify({ type: 'result', id, success: true, data: name }))
})
JS
  fake=$!
}
post() { # <json> [curl arguments]
  curl -s --max-time 40 -H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream' "${@:2}" -d "$1" "$url/mcp"
}
layers='{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"photopea_get_layers","arguments":{}}}'
answer() { post "$layers" | grep -o '"text":"[^"]*"'; }
code() { post "$layers" -o /dev/null -w '%{http_code}' "$@"; }

"$repo/.local/bin/photopea" 2>/dev/null
check 1 $? 'menu entry without a server fails'
check '--user start photopea' "$(cat "$work/systemctl")" 'menu entry starts the service'
check 1 "$(grep -c "can't start" "$work/notify-send")" "menu entry says it can't start"

serve
check 403 "$(code -H 'Origin: https://example.com')" 'a website is refused'
check 403 "$(code -H 'Host: example.com')" 'a name pointed at this machine is refused'
check 405 "$(curl -s -o /dev/null -w '%{http_code}' "$url/mcp")" 'GET /mcp'
check 0 "$(lines google-chrome-stable)" 'refused calls open nothing'

"$repo/.local/bin/photopea"
check "--app=$url" "$(cat "$work/google-chrome-stable")" 'menu entry opens the window'

window first
wait_for open status
check '"text":"first"' "$(answer)" 'an agent reaches the open window'
"$repo/.local/bin/photopea"
check 1 "$(grep -c 'already open' "$work/notify-send")" 'a second window is refused'
check 1 "$(lines google-chrome-stable)" 'and not opened'

# the service restarts, the window is back 3 s later
kill "$server" "$fake"
wait "$server" "$fake" 2>/dev/null
serve
answer >"$work/answer" &
asked=$!
sleep 3
window back
wait "$asked"
check '"text":"back"' "$(cat "$work/answer")" 'a dropped window is waited for'
check 1 "$(lines google-chrome-stable)" 'without opening another'

# the window was closed for good: two calls at once open one new window
kill "$fake"
wait_for closed status
answer >"$work/a" &
a=$!
answer >"$work/b" &
b=$!
wait_for 2 lines google-chrome-stable
sleep 9
wait_for 2 lines google-chrome-stable
window new
wait "$a" "$b"
check '"text":"new" "text":"new"' "$(cat "$work/a") $(cat "$work/b")" 'both calls reach the new window'
check 2 "$(lines google-chrome-stable)" 'two calls open one window'

[ "$fails" = 0 ] && echo 'ok: photopea'
exit "$((fails > 0))"
