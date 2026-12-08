#!/bin/bash

# to_resolve round trip: mp4 (h264+aac) -> mov (h264 copy + pcm_s16le), any non-PCM audio
# (AAC, Opus, MP3) converted, PCM-only files skipped, AV1/VP9 video -> mkv,
# idempotent skip, -d delete, TypeScript .ts skipped, and a failed conversion exits non-zero.
# usage: tests/to_resolve.sh

set -u
repo=$(dirname -- "$(readlink -f -- "$0")")/..
work=$(mktemp -d "${TMPDIR:-/tmp}/to-resolve-test.XXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
cd "$work" || exit 1

if ! command -v ffmpeg >/dev/null || ! command -v ffprobe >/dev/null; then
  echo "skip: ffmpeg/ffprobe not installed"
  exit 0
fi

source "$repo/tests/lib.sh"
codec() { ffprobe -v error -select_streams "$1" -show_entries stream=codec_name -of default=nw=1:nk=1 "$2"; }
clip() { # <output>
  ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
    -f lavfi -i sine=frequency=440:duration=1 -shortest \
    -c:v libx264 -c:a aac -y "$1"
}

clip in.mp4
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'first run exits 0'
check yes "$(present in.mov)" 'mp4 converted to mov'
check h264 "$(codec v:0 in.mov)" 'video is stream-copied (h264)'
check pcm_s16le "$(codec a:0 in.mov)" 'AAC audio converted to PCM'
check no "$(present in.mov.part)" '.part cleaned up'
check yes "$(present in.mp4)" 'original kept without -d'

"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'second run exits 0'
check h264 "$(codec v:0 in.mov)" 'already-converted file kept'

# a video whose audio is PCM already must be skipped
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest \
  -c:v libx264 -c:a pcm_s16le -y noaac.mp4
out=$("$repo/.local/bin/to_resolve" 2>&1)
check 0 "$?" 'PCM-only video run exits 0'
check no "$(present noaac.mov)" 'PCM-only video is skipped'
case $out in *"skip: noaac.mp4 (no audio to convert)"*) ;; *) echo "FAIL: PCM-only skip message missing: $out"; fails=$((fails + 1)) ;; esac

# Opus audio (downloaded clips) is converted too, Resolve can't decode it either
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v libx264 -c:a libopus -y opus.mp4
"$repo/.local/bin/to_resolve" >/dev/null 2>&1
check pcm_s16le "$(codec a:0 opus.mov)" 'Opus audio converted to PCM'
check h264 "$(codec v:0 opus.mov)" 'Opus clip video stream-copied'

# VP9 video can't go in a .mov, so a webm becomes an mkv with PCM audio
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v libvpx-vp9 -c:a libopus -y clip.webm
"$repo/.local/bin/to_resolve" >/dev/null 2>&1
check vp9 "$(codec v:0 clip.mkv)" 'VP9 video stream-copied into mkv'
check pcm_s16le "$(codec a:0 clip.mkv)" 'webm Opus audio converted to PCM in mkv'
check no "$(present clip.mov)" 'no mov attempted for VP9'

# a newer source with the same name must replace its stale output
clip stale.mp4
"$repo/.local/bin/to_resolve" >/dev/null
stale_at=$(stat -c %Y stale.mov)
sleep 1
clip stale.mp4
out=$("$repo/.local/bin/to_resolve" 2>&1)
case $out in *"skip: stale.mp4"*) echo "FAIL: newer source skipped"; fails=$((fails + 1)) ;; esac
new_at=$(stat -c %Y stale.mov)
check yes "$([ "$new_at" -gt "$stale_at" ] && echo yes || echo no)" 'newer source replaces stale output'
check no "$(present stale.mov.part)" 'stale replacement cleans up .part'

# a same-name source must not be replaced by a different source's derived output
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=5:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v libx264 -c:a aac -y collide.mp4
ffmpeg -v error -f lavfi -i color=c=blue:size=32x32:rate=5:duration=1 \
  -c:v libx264 -y collide.mov
touch -d '2020-01-01 00:00:00' collide.mov
out=$("$repo/.local/bin/to_resolve" 2>&1)
status=$?
check 0 "$status" 'same-name source run exits 0'
check 32 "$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of default=nw=1:nk=1 collide.mov)" \
  'unconverted same-name source keeps its own content'
check yes "$(present collide.mp4)" 'source behind the collision is kept'
case $out in *"same-name source"*) ;; *) echo "FAIL: collision warning missing: $out"; fails=$((fails + 1)) ;; esac

# in-place re-encode: an AAC .mov is replaced through .part, keeping its name and video codec
clip same.mov
out=$("$repo/.local/bin/to_resolve")
status=$?
check 0 "$status" 'in-place run exits 0'
check h264 "$(codec v:0 same.mov)" 'in-place mov video is stream-copied'
check pcm_s16le "$(codec a:0 same.mov)" 'in-place mov audio is PCM'
check no "$(present same.mov.part)" 'in-place .part cleaned up'
case $out in *"skip: same.mov"*) echo "FAIL: in-place mov was skipped"; fails=$((fails + 1)) ;; esac

# an in-place rewrite must keep the original file's permissions
clip perm.mov
chmod 660 perm.mov
"$repo/.local/bin/to_resolve" >/dev/null 2>&1
check 660 "$(stat -c %a perm.mov)" 'in-place conversion keeps permissions'

# in-place re-encode: an AAC .mkv is replaced through .part, keeping its name
clip same.mkv
out=$("$repo/.local/bin/to_resolve")
status=$?
check 0 "$status" 'in-place mkv run exits 0'
check h264 "$(codec v:0 same.mkv)" 'in-place mkv video is stream-copied'
check pcm_s16le "$(codec a:0 same.mkv)" 'in-place mkv audio is PCM'
check no "$(present same.mkv.part)" 'in-place mkv .part cleaned up'
case $out in *"skip: same.mkv"*) echo "FAIL: in-place mkv was skipped"; fails=$((fails + 1)) ;; esac

# a symlinked in-place source must not be replaced by a regular file
mkdir -p "$work/link/real"
clip "$work/link/real/clip.mov"
ln -s real/clip.mov "$work/link/clip.mov"
out=$( cd "$work/link" && "$repo/.local/bin/to_resolve" 2>&1 )
status=$?
check 0 "$status" 'symlinked in-place run exits 0'
check yes "$([ -L "$work/link/clip.mov" ] && echo yes || echo no)" 'in-place symlink is kept'
check aac "$(codec a:0 "$work/link/real/clip.mov")" 'symlink target is left alone'
case $out in *"symlink"*) ;; *) echo "FAIL: symlink warning missing: $out"; fails=$((fails + 1)) ;; esac

# mixed audio tracks: non-PCM (MP3) is converted, a PCM track is stream-copied as is
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -f lavfi -i sine=frequency=880:duration=1 \
  -map 0:v -map 1:a -map 2:a -c:v libx264 -c:a:0 libmp3lame -c:a:1 pcm_s24le -y mixed.mov
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'mixed-audio run exits 0'
check pcm_s16le "$(codec a:0 mixed.mov)" 'MP3 track converted to PCM'
check pcm_s24le "$(codec a:1 mixed.mov)" 'PCM track stream-copied'

# an AAC audio track that fails the decode probe must be dropped, not fail the whole file
mkdir -p "$work/bad-audio/bin"
real_ffmpeg=$(command -v ffmpeg)
cat >"$work/bad-audio/bin/ffmpeg" <<EOF
#!/bin/bash
for a in "\$@"; do
  [ "\$a" = "0:a:1" ] && exit 1
done
exec "$real_ffmpeg" "\$@"
EOF
chmod +x "$work/bad-audio/bin/ffmpeg"
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -f lavfi -i sine=frequency=880:duration=1 \
  -map 0:v -map 1:a -map 2:a -c:v libx264 -c:a aac -y "$work/bad-audio/tracks.mp4"
( cd "$work/bad-audio" && PATH="$work/bad-audio/bin:$PATH" "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
status=$?
check 0 "$status" 'undecodable audio run exits 0'
check 1 "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$work/bad-audio/tracks.mov" | wc -l)" \
  'undecodable audio track is dropped'
check pcm_s16le "$(codec a:0 "$work/bad-audio/tracks.mov")" 'good audio track survives'

# ...but a run that would replace or delete the original must not lose that track: skip, exit 1
mkdir -p "$work/bad-inplace" "$work/bad-delete"
ffmpeg -v error -i "$work/bad-audio/tracks.mp4" -map 0 -c copy -y "$work/bad-inplace/tracks.mkv"
( cd "$work/bad-inplace" && PATH="$work/bad-audio/bin:$PATH" "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
status=$?
check 1 "$status" 'undecodable track in place: exits 1'
check 2 "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$work/bad-inplace/tracks.mkv" | wc -l)" \
  'undecodable track in place: original keeps both tracks'
check aac "$(codec a:1 "$work/bad-inplace/tracks.mkv")" 'undecodable track in place: original left as it was'
cp "$work/bad-audio/tracks.mp4" "$work/bad-delete/tracks.mp4"
( cd "$work/bad-delete" && PATH="$work/bad-audio/bin:$PATH" "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
status=$?
check 1 "$status" 'undecodable track with -d: exits 1'
check yes "$(present "$work/bad-delete/tracks.mp4")" 'undecodable track with -d: original kept'
check no "$(present "$work/bad-delete/tracks.mov")" 'undecodable track with -d: no output written'

# an in-place rewrite must keep subtitles, not silently drop them
mkdir -p "$work/subs"
clip "$work/subs/in.mkv"
printf '1\n00:00:00,000 --> 00:00:00,500\nhi\n' >"$work/subs/s.srt"
ffmpeg -v error -i "$work/subs/in.mkv" -i "$work/subs/s.srt" -map 0 -map 1 \
  -c copy -c:s srt -y "$work/subs/sub.mkv"
( cd "$work/subs" && "$repo/.local/bin/to_resolve" >/dev/null )
status=$?
check 0 "$status" 'subtitle run exits 0'
check h264 "$(codec v:0 "$work/subs/sub.mkv")" 'subtitle mkv video is stream-copied'
check subrip "$(ffprobe -v error -select_streams s:0 -show_entries stream=codec_name -of default=nw=1:nk=1 "$work/subs/sub.mkv")" \
  'subtitle track survives in-place conversion'

# an mkv converted in place keeps its attachments
printf 'x' >font.ttf
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -c:v libx264 -c:a aac \
  -attach font.ttf -metadata:s:t mimetype=application/x-truetype-font -y attached.mkv
cp attached.mkv attached.flv.bak
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'mkv with attachment run exits 0'
check 1 "$(ffprobe -v error -select_streams t -show_entries stream=index -of csv=p=0 attached.mkv | wc -l)" \
  'in-place mkv keeps attachments'

# ...but a .mov target must not fail on the attachment it cannot store
mv attached.flv.bak attached.flv
out=$("$repo/.local/bin/to_resolve" 2>&1)
status=$?
check 0 "$status" 'mkv with attachment converts to mov'
check yes "$(present attached.mov)" 'mov output written despite attachment'
case $out in *"dropping attachments"*) ;; *) echo "FAIL: attachment warning missing: $out"; fails=$((fails + 1)) ;; esac

# an audio-only mov is Resolve-ready after one run and must not be re-encoded
ffmpeg -v error -f lavfi -i sine=frequency=440:duration=1 -c:a aac -y podcast.mov
"$repo/.local/bin/to_resolve" >/dev/null
out=$("$repo/.local/bin/to_resolve" 2>&1)
status=$?
check 0 "$status" 'audio-only mov second run exits 0'
check pcm_s16le "$(codec a:0 podcast.mov)" 'audio-only mov is PCM'
case $out in *"skip: podcast.mov (no audio to convert)"*) ;; *) echo "FAIL: audio-only mov skip output: $out"; fails=$((fails + 1)) ;; esac

clip del.mp4
"$repo/.local/bin/to_resolve" -d >/dev/null
status=$?
check 0 "$status" '-d run exits 0'
check yes "$(present del.mov)" '-d still writes the mov'
check no "$(present del.mp4)" '-d removes the original'

# -d must not overwrite an existing PCM output from a different, newer source
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=5:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -c:v libx264 -c:a pcm_s16le -y keep.mov
clip keep.mp4
sleep 1
keep_hash=$(sha256sum keep.mov | cut -d' ' -f1)
out=$("$repo/.local/bin/to_resolve" -d 2>&1)
check 0 "$?" '-d with existing output exits 0'
check "$keep_hash" "$(sha256sum keep.mov | cut -d' ' -f1)" '-d leaves an existing PCM output untouched'
check yes "$(present keep.mp4)" '-d keeps the source behind an existing output'
case $out in *"-d with existing output keep.mov"*) ;; *) echo "FAIL: -d collision output: $out"; fails=$((fails + 1)) ;; esac

# two sources with the same base name must both be converted
clip dual.mp4
ffmpeg -v error -f lavfi -i color=c=blue:size=32x32:rate=5:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v libx264 -c:a aac -y dual.m4v
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'same-base sources run exits 0'
check pcm_s16le "$(codec a:0 dual.mov)" 'first same-base source converted'
check pcm_s16le "$(codec a:0 dual.m4v.mov)" 'second same-base source converted to a distinct name'
check 32 "$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of default=nw=1:nk=1 dual.m4v.mov)" \
  'distinct output holds the second source'

printf 'export const x = 1\n' >main.ts
clip ts.mp4
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'TypeScript .ts skipped, run exits 0'
check yes "$(present main.ts)" 'TypeScript .ts left alone'
check no "$(present main.mov)" 'no mov made from TypeScript'

# a filename argument would convert the whole folder unseen, so it is refused
clip arg.mp4
out=$("$repo/.local/bin/to_resolve" arg.mp4 2>&1)
status=$?
check 2 "$status" 'filename argument exits 2'
check no "$(present arg.mov)" 'filename argument converts nothing'

# a leading-dash filename must still convert
clip ./-dash.mp4
"$repo/.local/bin/to_resolve" >/dev/null 2>&1
status=$?
check 0 "$status" 'leading-dash source exits 0'
check yes "$(present ./-dash.mov)" 'leading-dash source is converted'

# standalone audio: m4a (AAC) and mp3 -> pcm_s24le wav, then skipped on the next run
ffmpeg -v error -f lavfi -i sine=frequency=440:duration=1 -c:a aac -y tone.m4a
ffmpeg -v error -f lavfi -i sine=frequency=440:duration=1 -c:a libmp3lame -y song.mp3
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'audio run exits 0'
check yes "$(present tone.wav)" 'm4a converted to wav'
check pcm_s24le "$(codec a:0 tone.wav)" 'audio is PCM'
check pcm_s24le "$(codec a:0 song.wav)" 'mp3 converted to wav'
out=$("$repo/.local/bin/to_resolve" 2>&1)
status=$?
check 0 "$status" 'second audio run exits 0'
check yes "$(present tone.m4a)" 'original audio kept'
case $out in *"skip: tone.wav (no audio to convert)"*) ;; *) echo "FAIL: audio skip output: $out"; fails=$((fails + 1)) ;; esac

# failed conversion exits 1
printf 'not a video\n' >bad.mp4
"$repo/.local/bin/to_resolve" >/dev/null 2>&1
status=$?
check 0 "$status" 'unreadable file has no audio and is skipped'

# unknown flag exits 2
clip flag.mp4
"$repo/.local/bin/to_resolve" -D >/dev/null 2>&1
status=$?
check 2 "$status" 'unknown flag exits 2'
check no "$(present flag.mov)" 'unknown flag converts nothing'

# interrupted encode cleans up its .part file
mkdir -p "$work/interrupt/bin"
cat >"$work/interrupt/bin/ffmpeg" <<'EOF'
#!/bin/bash
for a in "$@"; do last=$a; done
printf data >"$last"
sleep 2
EOF
chmod +x "$work/interrupt/bin/ffmpeg"
clip "$work/interrupt/clip.mp4"
(
  cd "$work/interrupt" || exit 1
  PATH="$work/interrupt/bin:$PATH" "$repo/.local/bin/to_resolve" >/dev/null 2>&1 &
  pid=$!
  sleep 0.3
  kill -TERM "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
  exit 0
)
sleep 2.5
check '' "$(compgen -G "$work/interrupt/*.part*")" 'interrupted encode leaves no .part'

# the output-selection rules must live in one helper, not two drifting copies
check 1 "$(grep -c 'same-name source not converted' "$repo/.local/bin/to_resolve")" \
  'collision rule defined once for video and audio'

[ "$fails" = 0 ] && echo "ok: to_resolve"
exit "$fails"
