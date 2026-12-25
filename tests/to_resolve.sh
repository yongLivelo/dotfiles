#!/bin/bash

# to_resolve round trip: mp4 (h264+aac) -> mov (h264 copy + pcm_s24le), any non-PCM audio
# (AAC, Opus, MP3) converted, PCM-only files skipped, AV1/VP9 video -> mkv,
# idempotent skip, -d delete, TypeScript .ts skipped, a failed conversion exits non-zero, an
# existing file never replaced by an output (not even one that appears during the encode), data
# tracks and a phone's own tags (Apple, Android) never lost from an original (timecode and a video's
# chapters rebuilt), nor chapters of an audio file or cover art,
# names with a colon, 24-bit lossless audio unchanged, outputs over 4 GB (.wav can grow into
# RF64, .aiff refused), a source ffmpeg can't read to the end kept, holes in the audio filled with
# silence, recording and modified dates kept, and only real leftover .part files cleaned up.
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
check pcm_s24le "$(codec a:0 in.mov)" 'AAC audio converted to PCM'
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
check pcm_s24le "$(codec a:0 opus.mov)" 'Opus audio converted to PCM'
check h264 "$(codec v:0 opus.mov)" 'Opus clip video stream-copied'

# VP9 video can't go in a .mov, so a webm becomes an mkv with PCM audio
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v libvpx-vp9 -c:a libopus -y clip.webm
"$repo/.local/bin/to_resolve" >/dev/null 2>&1
check vp9 "$(codec v:0 clip.mkv)" 'VP9 video stream-copied into mkv'
check pcm_s24le "$(codec a:0 clip.mkv)" 'webm Opus audio converted to PCM in mkv'
check no "$(present clip.mov)" 'no mov attempted for VP9'

# an existing .mov is never replaced, not even by a newer source with the same name: it may be your
# own master (a ProRes export with PCM audio next to its .mp4 copy), not an earlier output
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v prores_ks -c:a pcm_s16le -y master.mov
master_hash=$(sha256sum master.mov | cut -d' ' -f1)
sleep 1
clip master.mp4
out=$("$repo/.local/bin/to_resolve" 2>&1)
check 0 "$?" 'existing output run exits 0'
check "$master_hash" "$(sha256sum master.mov | cut -d' ' -f1)" 'a newer same-name source never replaces an existing .mov'
check yes "$(present master.mp4)" 'the source behind an existing output is kept'
case $out in *"master.mov already exists"*) ;; *) echo "FAIL: existing-output skip not reported: $out"; fails=$((fails + 1)) ;; esac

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
case $out in *"collide.mov already exists"*) ;; *) echo "FAIL: collision warning missing: $out"; fails=$((fails + 1)) ;; esac

# in-place re-encode: an AAC .mov is replaced through .part, keeping its name and video codec
clip same.mov
out=$("$repo/.local/bin/to_resolve")
status=$?
check 0 "$status" 'in-place run exits 0'
check h264 "$(codec v:0 same.mov)" 'in-place mov video is stream-copied'
check pcm_s24le "$(codec a:0 same.mov)" 'in-place mov audio is PCM'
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
check pcm_s24le "$(codec a:0 same.mkv)" 'in-place mkv audio is PCM'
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
check pcm_s24le "$(codec a:0 mixed.mov)" 'MP3 track converted to PCM'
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
check pcm_s24le "$(codec a:0 "$work/bad-audio/tracks.mov")" 'good audio track survives'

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

# a data track (telemetry) isn't copied: with -d the original must stay, without -d it is noted;
# a timecode track (tmcd) is rebuilt by the mov muxer, so a camera .mov still converts in place
mkdir -p "$work/data-delete" "$work/data-keep" "$work/timecode"
printf KLV >"$work/raw.bin"
clip "$work/base.ts"
ffmpeg -v error -i "$work/base.ts" -f data -i "$work/raw.bin" -map 0 -map 1 -c copy -y "$work/data-delete/cam.ts"
cp "$work/data-delete/cam.ts" "$work/data-keep/cam.ts"
( cd "$work/data-delete" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 1 "$?" 'data track with -d: exits 1'
check yes "$(present "$work/data-delete/cam.ts")" 'data track with -d: original kept'
check no "$(present "$work/data-delete/cam.mov")" 'data track with -d: no output written'
out=$(cd "$work/data-keep" && "$repo/.local/bin/to_resolve" 2>&1)
check 0 "$?" 'data track without -d: exits 0'
check pcm_s24le "$(codec a:0 "$work/data-keep/cam.mov")" 'data track without -d: converted'
case $out in *"dropping data tracks"*) ;; *) echo "FAIL: data track note missing: $out"; fails=$((fails + 1)) ;; esac
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 -f lavfi -i sine=duration=1 -shortest \
  -c:v libx264 -c:a aac -timecode 01:00:00:00 -y "$work/timecode/tc.mov"
timecode() { ffprobe -v error -select_streams d -show_entries stream_tags=timecode -of default=nw=1:nk=1 "$1"; }
tc=$(timecode "$work/timecode/tc.mov")
( cd "$work/timecode" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
check 0 "$?" 'timecode mov: exits 0'
check pcm_s24le "$(codec a:0 "$work/timecode/tc.mov")" 'timecode mov: converted in place'
check "$tc" "$(timecode "$work/timecode/tc.mov")" 'timecode mov: timecode kept'

# Apple's own tags (GPS position, camera model) are dropped by the mov muxer: same rule; an mkv keeps them
mkdir -p "$work/apple" "$work/apple-delete" "$work/apple-mkv"
ffmpeg -v error -i in.mp4 -c copy -movflags use_metadata_tags -metadata com.apple.quicktime.model=iPhone -y "$work/apple/tagged.mov"
cp "$work/apple/tagged.mov" "$work/apple-delete/tagged.mp4"
ffmpeg -v error -i "$work/apple/tagged.mov" -c copy -y "$work/apple-mkv/tagged.mkv"
model() { ffprobe -v error -show_entries format_tags -of default=nw=1 "$1" | grep -i '^TAG:com\.apple\.quicktime\.model=' | cut -d= -f2; }
( cd "$work/apple" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
check 1 "$?" 'Apple tags in place: exits 1'
check iPhone "$(model "$work/apple/tagged.mov")" 'Apple tags in place: original left as it was'
( cd "$work/apple-delete" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 1 "$?" 'Apple tags with -d: exits 1'
check iPhone "$(model "$work/apple-delete/tagged.mp4")" 'Apple tags with -d: original kept'
( cd "$work/apple-mkv" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
check 0 "$?" 'Apple tags in an mkv: exits 0'
check pcm_s24le "$(codec a:0 "$work/apple-mkv/tagged.mkv")" 'Apple tags in an mkv: converted in place'
check iPhone "$(model "$work/apple-mkv/tagged.mkv")" 'Apple tags in an mkv: kept'

# Android's own tags (camera model, slow-motion frame rate) follow the same rule, but not its version
# number or a normal frame rate: ordinary clips have them. The GPS position is kept, as the mov muxer
# knows that tag
mkdir -p "$work/android" "$work/android-normal"
ffmpeg -v error -i in.mp4 -c copy -movflags use_metadata_tags -metadata com.android.version=16 \
  -metadata com.android.capture.fps=30.000000 -metadata location=+01.0000+002.0000/ -y "$work/android-normal/phone.mp4"
ffmpeg -v error -i "$work/android-normal/phone.mp4" -c copy -movflags use_metadata_tags \
  -metadata com.android.capture.fps=120.000000 -y "$work/android/phone.mp4"
( cd "$work/android" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 1 "$?" 'Android tags with -d: exits 1'
check phone.mp4 "$(ls "$work/android")" 'Android tags with -d: original kept, no output written'
( cd "$work/android-normal" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 0 "$?" 'an ordinary Android clip with -d: exits 0'
check phone.mov "$(ls "$work/android-normal")" 'an ordinary Android clip with -d: converted'
check +01.0000+002.0000/ "$(ffprobe -v error -show_entries format_tags=location -of default=nw=1:nk=1 "$work/android-normal/phone.mov")" \
  'the GPS position of an Android video is kept'

# cover art (a picture stream) isn't kept by any output: same rule as a data track
mkdir -p "$work/cover-song" "$work/cover-mkv" "$work/cover-keep"
ffmpeg -v error -f lavfi -i color=red:s=64x64:d=1 -frames:v 1 -y "$work/cover.png"
ffmpeg -v error -f lavfi -i sine=duration=1 -i "$work/cover.png" -map 0 -map 1 -c:a aac -c:v png \
  -disposition:v attached_pic -y "$work/cover-song/song.m4a"
cp "$work/cover-song/song.m4a" "$work/cover-keep/song.m4a"
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 -f lavfi -i sine=duration=1 -shortest \
  -c:v libx264 -c:a aac -attach "$work/cover.png" -metadata:s:t mimetype=image/png \
  -metadata:s:t filename=cover.png -y "$work/cover-mkv/clip.mkv"
( cd "$work/cover-song" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 1 "$?" 'cover art with -d: exits 1'
check yes "$(present "$work/cover-song/song.m4a")" 'cover art with -d: original kept'
check no "$(present "$work/cover-song/song.wav")" 'cover art with -d: no output written'
( cd "$work/cover-mkv" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
check 1 "$?" 'cover art in place: exits 1'
check aac "$(codec a:0 "$work/cover-mkv/clip.mkv")" 'cover art in place: original left as it was'
out=$(cd "$work/cover-keep" && "$repo/.local/bin/to_resolve" 2>&1)
check 0 "$?" 'cover art without -d: exits 0'
check pcm_s24le "$(codec a:0 "$work/cover-keep/song.wav")" 'cover art without -d: converted'
case $out in *"dropping cover art"*) ;; *) echo "FAIL: cover art note missing: $out"; fails=$((fails + 1)) ;; esac

# chapters (an m4a's chapter track, an mp3's ID3 chapters) can't go into a wav: with -d the original stays
mkdir -p "$work/chapters"
printf ';FFMETADATA1\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=500\ntitle=One\n[CHAPTER]\nTIMEBASE=1/1000\nSTART=500\nEND=1000\ntitle=Two\n' >"$work/chapters.txt"
ffmpeg -v error -f lavfi -i sine=duration=1 -i "$work/chapters.txt" -map_chapters 1 -c:a aac -y "$work/chapters/book.m4a"
ffmpeg -v error -f lavfi -i sine=duration=1 -i "$work/chapters.txt" -map_chapters 1 -y "$work/chapters/talk.mp3"
( cd "$work/chapters" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 1 "$?" 'chapters with -d: exits 1'
check yes "$(present "$work/chapters/book.m4a")" 'm4a chapters with -d: original kept'
check yes "$(present "$work/chapters/talk.mp3")" 'mp3 chapters with -d: original kept'
check no "$(present "$work/chapters/book.wav")" 'chapters with -d: no output written'

# ...but a video's chapters are kept, so its chapter track stops neither -d nor an in-place conversion
mkdir -p "$work/video-chapters"
ffmpeg -v error -i in.mp4 -i "$work/chapters.txt" -map 0 -map_chapters 1 -c copy -y "$work/video-chapters/del.mp4"
ffmpeg -v error -i "$work/video-chapters/del.mp4" -map 0:v -map 0:a -c copy -y "$work/video-chapters/inplace.mov"
ffmpeg -v error -i "$work/video-chapters/del.mp4" -map 0:v -map 0:a -c:v libvpx-vp9 -c:a copy -y "$work/video-chapters/vp9.mp4"
( cd "$work/video-chapters" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1 )
check 0 "$?" 'videos with chapters and -d: exits 0'
for f in del.mov inplace.mov vp9.mkv; do
  check pcm_s24le "$(codec a:0 "$work/video-chapters/$f")" "a video with chapters is converted ($f)"
  check '0.000000,0.500000,One 0.500000,1.000000,Two' \
    "$(ffprobe -v error -show_entries chapter=start_time,end_time:chapter_tags=title -of csv=p=0 "$work/video-chapters/$f" | paste -sd' ')" \
    "a video's chapters are kept ($f)"
done
# ...unless it has two chapter tracks (titles in two languages), as only one is kept. ffmpeg can't write
# such a file, so a shim adds the second track to what ffprobe lists
mkdir -p "$work/two-chapters/bin"
cat >"$work/two-chapters/bin/ffprobe" <<EOF
#!/bin/bash
"$(command -v ffprobe)" "\$@"
case "\$*" in *codec_tag_string*) echo text ;; esac
EOF
chmod +x "$work/two-chapters/bin/ffprobe"
ffmpeg -v error -i in.mp4 -i "$work/chapters.txt" -map 0 -map_chapters 1 -c copy -y "$work/two-chapters/film.mov"
( cd "$work/two-chapters" && PATH="$work/two-chapters/bin:$PATH" "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
check 1 "$?" 'two chapter tracks in place: exits 1'
check aac "$(codec a:0 "$work/two-chapters/film.mov")" 'two chapter tracks in place: original left as it was'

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
check pcm_s24le "$(codec a:0 podcast.mov)" 'audio-only mov is PCM'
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
case $out in *"keep.mov already exists"*) ;; *) echo "FAIL: -d collision output: $out"; fails=$((fails + 1)) ;; esac

# two sources with the same base name must both be converted
clip dual.mp4
ffmpeg -v error -f lavfi -i color=c=blue:size=32x32:rate=5:duration=1 \
  -f lavfi -i sine=frequency=440:duration=1 -shortest -c:v libx264 -c:a aac -y dual.m4v
"$repo/.local/bin/to_resolve" >/dev/null
status=$?
check 0 "$status" 'same-base sources run exits 0'
check pcm_s24le "$(codec a:0 dual.mov)" 'first same-base source converted'
check pcm_s24le "$(codec a:0 dual.m4v.mov)" 'second same-base source converted to a distinct name'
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

# a colon in a name is not a protocol ("10:30.mp4", "Part2: x.mp4"): video, in place and audio-only
mkdir -p "$work/colon"
clip "$work/colon/10:30.mp4"
clip "$work/colon/Part2: x.mov"
ffmpeg -v error -f lavfi -i sine=duration=1 -y "$work/colon/take:1.mp3"
( cd "$work/colon" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1 )
check 0 "$?" 'names with a colon exit 0'
check pcm_s24le "$(codec a:0 "$work/colon/10:30.mov")" 'a video with a colon in its name is converted'
check pcm_s24le "$(codec a:0 "$work/colon/Part2: x.mov")" 'a video with a colon in its name is converted in place'
check pcm_s24le "$(codec a:0 "$work/colon/take:1.wav")" 'an audio file with a colon in its name is converted'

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

# a killed run's leftover (<output>.part.<pid of a gone process>) is removed at start, but a file
# that only looks like one (".Part.2" in its name) is yours and stays
mkdir -p "$work/parts"
(exit 0) &
dead=$!
wait "$dead"
printf x >"$work/parts/Lecture.Part.2.mov"
printf x >"$work/parts/notes.part.1.txt"
printf x >"$work/parts/clip.mov.part.$dead"
printf x >"$work/parts/root.mov.part.1" # PID 1 is alive but not ours: kill -0 fails with EPERM
(cd "$work/parts" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1)
check yes "$(present "$work/parts/Lecture.Part.2.mov")" 'a video with .Part.2 in its name is kept'
check yes "$(present "$work/parts/notes.part.1.txt")" 'any other file with .part.1 in its name is kept'
check no "$(present "$work/parts/clip.mov.part.$dead")" 'a leftover part of a killed run is removed'
check yes "$(present "$work/parts/root.mov.part.1")" "a part of another user's live process is kept"

# a file that appears at the output name while the encode runs (a Resolve export) is never replaced,
# and -d keeps the source then: an ffmpeg shim writes "export.mov" just before it finishes
mkdir -p "$work/race" "$work/shim"
real_ffmpeg=$(command -v ffmpeg)
cat >"$work/shim/ffmpeg" <<EOF
#!/bin/bash
"$real_ffmpeg" "\$@" || exit
case \${!#} in *.part.[0-9]*) out=\${!#}; printf master >"\${out%.part.*}" ;; esac
EOF
chmod +x "$work/shim/ffmpeg"
(cd "$work/race" && clip export.mp4 && PATH="$work/shim:$PATH" "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1)
check 1 "$?" 'an output that appeared during the encode exits non-zero'
check master "$(cat "$work/race/export.mov")" 'a file that appeared during the encode is not replaced'
check yes "$(present "$work/race/export.mp4")" '-d keeps the source when its output could not be written'
check "" "$(cd "$work/race" && ls ./*.part.* 2>/dev/null)" 'no .part left after a refused output'

# 24-bit lossless audio keeps every bit when the original is replaced
audio_md5() { ffmpeg -v error -i "$1" -map 0:a -c:a pcm_s24le -f md5 -; }
mkdir -p "$work/lossless"
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 \
  -f lavfi -i 'aevalsrc=0.3*sin(2*PI*441.7*t):d=1' \
  -c:v libx264 -c:a flac -sample_fmt s32 -bits_per_raw_sample 24 -y "$work/lossless/flac.mkv"
before=$(audio_md5 "$work/lossless/flac.mkv")
(cd "$work/lossless" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1)
check pcm_s24le "$(codec a:0 "$work/lossless/flac.mkv")" '24-bit FLAC converted to PCM in place'
check "$before" "$(audio_md5 "$work/lossless/flac.mkv")" '24-bit FLAC audio is identical after the conversion'

# a source that can't be read to the end (half-copied, or a failing card) is never replaced or deleted
mkdir -p "$work/partial"
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=5 -f lavfi -i sine=duration=5 \
  -c:v libx264 -c:a aac -movflags +faststart -y "$work/partial/half.mp4"
truncate -s "$(($(stat -c %s "$work/partial/half.mp4") / 2))" "$work/partial/half.mp4"
(cd "$work/partial" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1)
check 1 "$?" 'a half-copied .mp4 exits 1'
check half.mp4 "$(ls "$work/partial")" 'a half-copied .mp4 is kept with -d, with no output or .part left'

# over 4 GB a plain .wav header is broken: ffmpeg reserves a JUNK chunk, which becomes the RF64 one, only
# with -rf64 auto. .aiff has no large form, so the original must stay (the shim grows the output, sparse)
mkdir -p "$work/large/bin"
ffmpeg -v error -f lavfi -i sine=duration=1 -y "$work/large/long.mp3"
ffmpeg -v error -f lavfi -i sine=duration=1 -c:a adpcm_ima_qt -y "$work/large/long.aiff"
aiff_hash=$(sha256sum "$work/large/long.aiff" | cut -d' ' -f1)
cat >"$work/large/bin/ffmpeg" <<EOF
#!/bin/bash
"$real_ffmpeg" "\$@" || exit
case \${!#} in *.aiff.part.*) truncate -s 4G "\${!#}" ;; esac
EOF
chmod +x "$work/large/bin/ffmpeg"
out=$(cd "$work/large" && PATH="$work/large/bin:$PATH" "$repo/.local/bin/to_resolve" 2>&1)
check 1 "$?" 'an .aiff over 4 GB exits 1'
check "$aiff_hash" "$(sha256sum "$work/large/long.aiff" | cut -d' ' -f1)" 'an .aiff over 4 GB: original left as it was'
check '' "$(compgen -G "$work/large/*.part*")" 'an .aiff over 4 GB: no .part left'
case $out in *"over 4 GB"*) ;; *) echo "FAIL: .aiff size message missing: $out"; fails=$((fails + 1)) ;; esac
check JUNK "$(head -c 200 "$work/large/long.wav" | grep -ao JUNK)" 'a .wav can grow into RF64'

# a hole in the audio (packets missing from 1 s to 3 s) becomes silence: .mov and .wav don't keep it, so
# the beep at 4 s would play at 2 s
mkdir -p "$work/hole"
ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=6 \
  -f lavfi -i "aevalsrc='if(gte(t,4),0.5*sin(2*PI*1000*t),0)':d=6" -af "aselect='not(between(t,1,3))'" \
  -c:v libx264 -c:a aac -y "$work/hole/video.mp4"
ffmpeg -v error -i "$work/hole/video.mp4" -map 0:a -c copy -y "$work/hole/audio.m4a"
(cd "$work/hole" && "$repo/.local/bin/to_resolve" >/dev/null 2>&1)
check 0 "$?" 'audio with a hole exits 0'
for f in video.mov audio.wav; do
  beep=$(ffmpeg -nostdin -i "$work/hole/$f" -map 0:a -af silencedetect=n=-30dB:d=0.3 -f null - 2>&1 |
    sed -n 's/.*silence_end: \([0-9]*\.[0-9]\).*/\1/p')
  check 4.0 "$beep" "a hole in the audio keeps the sound after it in sync ($f)"
done

# the recording date inside a video and the file's modified date survive, in place and with -d
mkdir -p "$work/dates"
for f in cam.mov screen.mkv phone.mp4; do
  ffmpeg -v error -f lavfi -i testsrc=size=64x64:rate=10:duration=1 -f lavfi -i sine=duration=1 \
    -c:v libx264 -c:a aac -metadata creation_time=2024-01-02T03:04:05Z -y "$work/dates/$f"
done
ffmpeg -v error -f lavfi -i sine=duration=1 -y "$work/dates/memo.mp3"
touch -d @1704164645 "$work/dates"/*
(cd "$work/dates" && "$repo/.local/bin/to_resolve" -d >/dev/null 2>&1)
check 0 "$?" 'dated files exit 0'
for f in cam.mov screen.mkv phone.mov; do
  check pcm_s24le "$(codec a:0 "$work/dates/$f")" "a dated video is converted ($f)"
  check 2024-01-02T03:04:05.000000Z "$(ffprobe -v error -show_entries format_tags=creation_time -of default=nw=1:nk=1 "$work/dates/$f")" \
    "the recording date is kept ($f)"
done
for f in cam.mov screen.mkv phone.mov memo.wav; do
  check 1704164645 "$(stat -c %Y "$work/dates/$f")" "the modified date is kept ($f)"
done

[ "$fails" = 0 ] && echo "ok: to_resolve"
exit "$fails"
