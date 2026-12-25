#!/bin/bash

# whisper-cli (dictation through Gemini) against a fake Gemini on 127.0.0.1: the recording, key and
# settings arrive, the text comes back as Voxtype reads it, and every failure writes no text and says
# why in a notification, never showing the key. Also: no file in the repo holds a Google API key.
# usage: tests/whisper-cli.sh   (about 17 seconds, the time it takes to give up on a silent server)

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/whisper-cli-test.XXXXXX") || exit 1
server=
trap '[ -n "$server" ] && kill "$server"; rm -rf -- "$work"' EXIT
source "$repo/tests/lib.sh"

# notify-send -a APP TITLE BODY: keeps the body in the HOME of that run
mkdir "$work/bin"
# shellcheck disable=SC2016 # for the shim, not this shell
printf '#!/bin/sh\necho "$4" >>"$HOME/said"\n' >"$work/bin/notify-send"
chmod +x "$work/bin/notify-send"

# The address ends in what the server should do. It saves what it got as <mode>.json
cat >"$work/server.mjs" <<'JS'
import { createHash } from 'node:crypto'
import { writeFileSync } from 'node:fs'
import { createServer } from 'node:http'
const work = process.argv[2]
const server = createServer().on('upgrade', (req, socket) => {
  const mode = req.url.slice(1)
  const accept = createHash('sha1').update(req.headers['sec-websocket-key'] + '258EAFA5-E914-47DA-95CA-C5AB0DC85B11').digest('base64')
  socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`)
  const frame = (op, data) => socket.write(Buffer.concat([Buffer.from([0x80 | op, data.length]), data]))
  const send = m => frame(2, Buffer.from(JSON.stringify(m))) // binary frames, like Google's
  const close = (code, why) => frame(8, Buffer.concat([Buffer.from([code >> 8, code & 255]), Buffer.from(why)]))
  const got = { key: req.headers['x-goog-api-key'], url: req.url, order: [], audio: [] }
  const message = m => {
    if (m.setup) {
      got.setup = m.setup
      if (mode === 'refused') return close(1007, 'API key not valid. Please pass a valid API key.')
      if (mode === 'limit') return close(1011, 'You exceeded your current quota.')
      if (mode === 'other') return close(1011, `Broken for ${got.key}`)
      if (mode === 'silent') return
      return send({ setupComplete: {} })
    }
    const r = m.realtimeInput
    if (r.audio) got.audio.push(r.audio.data), (got.mime = r.audio.mimeType)
    else got.order.push(...Object.keys(r), got.audio.length ? 'after audio' : 'before audio')
    if (!r.activityEnd) return
    got.audio = Buffer.concat(got.audio.map(a => Buffer.from(a, 'base64'))).toString('base64')
    writeFileSync(`${work}/${mode}.json`, JSON.stringify(got))
    if (mode === 'drop') return socket.destroy()
    if (mode === 'ok') {
      send({ serverContent: { interimInputTranscription: { text: 'wrong guess' } } })
      send({ serverContent: { inputTranscription: { text: 'Olá "niri",\nit works. ' } } })
      send({ serverContent: { inputTranscription: { text: 'Second part.' } } })
    }
    send({ serverContent: {}, voiceActivity: { type: 'ACTIVITY_END' } })
  }
  let buf = Buffer.alloc(0)
  socket.on('error', () => {}).on('data', d => {
    buf = Buffer.concat([buf, d])
    for (;;) {
      if (buf.length < 2) return
      let n = buf[1] & 127, at = 2
      if (n === 126) (at = 4), (n = buf.length < 4 ? Infinity : buf.readUInt16BE(2))
      if (buf.length < at + 4 + n) return
      const mask = buf.subarray(at, at + 4), data = Buffer.from(buf.subarray(at + 4, at + 4 + n)).map((b, i) => b ^ mask[i % 4])
      if ((buf[0] & 15) === 1) message(JSON.parse(data))
      if ((buf[0] & 15) === 8) return socket.end() // the client confirmed the close
      buf = buf.subarray(at + 4 + n)
    }
  })
}).listen(0, '127.0.0.1', () => writeFileSync(`${work}/port`, `${server.address().port}`))
JS
node "$work/server.mjs" "$work" &
server=$!
for _ in {1..50}; do [ -s "$work/port" ] && break; sleep 0.1; done
port=$(cat "$work/port")

# one second of a 16 kHz mono 16-bit recording, as Voxtype writes it
python3 - "$work/clip.wav" <<'PY'
import sys, wave
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(1), w.setsampwidth(2), w.setframerate(16000)
    w.writeframes(bytes(i % 251 for i in range(32000)))
PY

run() { # <name> <key> <url>: runs it as Voxtype does; result in $work/<name>-home
  local home=$work/$1-home
  mkdir -p "$home/.config"
  : >"$home/said"
  [ -n "$2" ] && printf '%s\n' "$2" >"$home/.config/gemini-api-key"
  local start=$SECONDS
  HOME=$home PATH="$work/bin:$PATH" GEMINI_LIVE_URL=$3 bash "$repo/.local/bin/whisper-cli" --model /dev/null \
    --file "$work/clip.wav" --output-json --output-file "$home/out" --threads 4 --no-prints >"$home/log" 2>&1
  echo $? >"$home/code"
  echo $((SECONDS - start)) >"$home/took"
}
is() { # <name> <exit code> <text file yes/no> <notification starts with>
  local home=$work/$1-home
  check "$2" "$(cat "$home/code")" "$1: exit code"
  check "$3" "$(present "$home/out.json")" "$1: writes a transcript"
  check "$4" "$(head -c ${#4} "$home/said")" "$1: notification"
  check '' "$(grep -rl secret-key "$home" --exclude=gemini-api-key)" "$1: the key shows up nowhere"
}

# they don't depend on each other, so they run together
url=ws://127.0.0.1:$port
pids=()
for mode in ok nothing refused limit other drop silent; do run $mode secret-key-1 "$url/$mode" & pids+=($!); done
run nokey '' "$url/nokey" & pids+=($!)
run badkey 'secret-key 1' "$url/badkey" & pids+=($!)
run offline secret-key-1 ws://127.0.0.1:1/ & pids+=($!)
wait "${pids[@]}"

is ok 0 yes ''
check '' "$(cat "$work/ok-home/said")" 'ok: no notification'
check '{"transcription":[{"text":"Olá \"niri\", it works. Second part."}]}' "$(cat "$work/ok-home/out.json")" 'ok: final text on one line, no guesses'
check 600 "$(stat -c %a "$work/ok-home/out.json")" 'ok: only I can read the transcript'
is nothing 0 yes 'Nothing was typed: no speech heard'
check '{"transcription":[{"text":""}]}' "$(cat "$work/nothing-home/out.json")" 'nothing: empty transcript'
is refused 1 no 'Nothing was typed: Google refused the API key'
is limit 1 no "Nothing was typed: Gemini's limit is reached"
is other 1 no 'Nothing was typed: Google answered: Broken for <key>'
is drop 1 no 'Nothing was typed: the connection to Google dropped'
is silent 1 no 'Nothing was typed: Google took too long'
took=$(cat "$work/silent-home/took")
check yes "$([ "$took" -ge 14 ] && [ "$took" -le 17 ] && echo yes || echo "$took s")" 'silent: gives up after about 15 seconds'
is nokey 1 no 'Nothing was typed: no API key in ~/.config/gemini-api-key'
is badkey 1 no 'Nothing was typed: ~/.config/gemini-api-key should hold only the key'
is offline 1 no 'Nothing was typed: no connection to Google'

got() { jq -rc "$1" "$work/ok.json"; }
check secret-key-1 "$(got .key)" 'the key goes in the header'
check /ok "$(got .url)" 'the key is not in the address'
check models/gemini-transcribe-live-1 "$(got .setup.model)" 'model'
check true "$(got .setup.realtimeInputConfig.automaticActivityDetection.disabled)" 'the recording is one turn, never cut at pauses'
check null "$(got .setup.inputAudioTranscription.languageCodes)" 'the model detects the language'
check true "$(got '.setup.inputAudioTranscription.customVocabulary | contains(["CodeCompanion", "Claude Code"])')" 'custom words'
check '["activityStart","before audio","activityEnd","after audio"]' "$(got .order)" 'start, audio, end'
check 'audio/pcm;rate=16000' "$(got .mime)" 'audio type'
check yes "$(got .audio | base64 -d | cmp -s - <(tail -c 32000 "$work/clip.wav") && echo yes)" 'the whole recording arrives, without the WAV header'

check '' "$(git -C "$repo" grep --untracked -lE 'AIza[0-9A-Za-z_-]{35}|AQ\.[0-9A-Za-z_-]{40,}')" 'no Google API key in the repo'

[ "$fails" = 0 ] && echo "ok: whisper-cli"
exit "$fails"
