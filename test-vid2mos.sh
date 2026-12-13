#!/bin/bash
# test-vid2mos.sh - test vid2mos-hardened.sh against synthetic media.
#
# Usage:
#   ./test-vid2mos.sh [--script PATH] [--bin-dir DIR] [--compare ORIGINAL_SCRIPT]
#
#   --script   script under test           (default: vid2mos-hardened.sh beside this file)
#   --bin-dir  folder with ffmpeg+ffprobe  (default: /usr/local/aw/bin, P5's own build)
#   --compare  also run the ORIGINAL script on every case and print what it does
#              (informational only, never counts as pass/fail)
#
# Everything runs in a private temp folder; nothing in /Library or the real /tmp
# preview area is touched. Exit status is 0 only if every check passes.

HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="$HERE/vid2mos-hardened.sh"
BIN_DIR="/usr/local/aw/bin"
ORIGINAL=""

while [ $# -gt 0 ]; do
    case "$1" in
        --script)  SCRIPT="$2"; shift 2;;
        --bin-dir) BIN_DIR="$2"; shift 2;;
        --compare) ORIGINAL="$2"; shift 2;;
        *) echo "unknown option: $1"; exit 2;;
    esac
done

FFMPEG="$BIN_DIR/ffmpeg"
[ -x "$SCRIPT" ] || { echo "script not executable: $SCRIPT"; exit 2; }
[ -x "$FFMPEG" ] || { echo "ffmpeg not found at $FFMPEG (use --bin-dir)"; exit 2; }

WORK="$(mktemp -d /tmp/vid2mos-test.XXXXXX)" || exit 2
trap 'rm -rf "$WORK"' EXIT
MEDIA="$WORK/media"; OUT="$WORK/out"; mkdir -p "$MEDIA" "$OUT"

pass=0; fail=0
ok()   { pass=$((pass+1)); printf '  PASS  %s\n' "$1"; }
bad()  { fail=$((fail+1)); printf '  FAIL  %s\n' "$1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# Run the script under test. Sets: OUTTXT ERRTXT RC SECS. Extra env can be put before the call.
run() {
    local start=$SECONDS
    OUTTXT=$("$SCRIPT" "$@" 2> "$WORK/stderr.txt" < /dev/null)
    RC=$?
    SECS=$(( SECONDS - start ))
    ERRTXT=$(cat "$WORK/stderr.txt")
}
export VID2MOS_BIN_DIR="$BIN_DIR" VID2MOS_TMP="$OUT" VID2MOS_LOG="$WORK/vid2mos.log"
# The fallback ffmpeg (1.4.0) is off unless a test turns it on, so this machine's
# /usr/local/bin cannot change any other result.
export VID2MOS_FALLBACK_BIN_DIR=""

is_one_line()  { [ "$(printf '%s\n' "$OUTTXT" | grep -c .)" -eq 1 ]; }
is_jpeg()      { [ -s "$1" ] && [ "$(head -c 2 "$1" | xxd -p)" = "ffd8" ]; }

gen() {  # gen <file> <ffmpeg args...>   quiet synthetic media
    local f="$1"; shift
    "$FFMPEG" -nostdin -hide_banner -loglevel error -y "$@" "$f" || { echo "could not create $f"; exit 2; }
}

echo "Script under test : $SCRIPT"
echo "ffmpeg            : $($FFMPEG -version 2>&1 | head -1)"
echo "Working folder    : $WORK"
echo

# ----------------------------------------------------------------- media set
gen "$MEDIA/normal.mp4"      -f lavfi -i "testsrc=duration=30:size=640x360:rate=25" -c:v mpeg4 -pix_fmt yuv420p
gen "$MEDIA/short3s.mp4"     -f lavfi -i "testsrc=duration=3:size=640x360:rate=25"  -c:v mpeg4 -pix_fmt yuv420p
gen "$MEDIA/five-frames.mp4" -f lavfi -i "testsrc=duration=0.2:size=320x180:rate=25" -c:v mpeg4 -pix_fmt yuv420p
gen "$MEDIA/nocount.ts"      -f lavfi -i "testsrc=duration=20:size=640x360:rate=25" -c:v mpeg4 -pix_fmt yuv420p -f mpegts
gen "$MEDIA/still.jpg"       -f lavfi -i "testsrc=size=320x240" -frames:v 1
gen "$MEDIA/with space & ünï.mp4" -f lavfi -i "testsrc=duration=12:size=320x180:rate=25" -c:v mpeg4 -pix_fmt yuv420p
mkdir -p "$MEDIA/a" "$MEDIA/b"
gen "$MEDIA/a/clip.mp4" -f lavfi -i "testsrc=duration=12:size=320x180:rate=25" -c:v mpeg4 -pix_fmt yuv420p
gen "$MEDIA/b/clip.mp4" -f lavfi -i "smptebars=duration=12:size=320x180:rate=25" -c:v mpeg4 -pix_fmt yuv420p
echo "this is not a video" > "$MEDIA/notes.mp4"
: > "$MEDIA/empty.mov"

# --------------------------------------------------------------------- tests
echo "1. Normal video"
run "$MEDIA/normal.mp4"
check "exit 0"                        '[ $RC -eq 0 ]'
check "stdout is exactly one path"    'is_one_line'
check "output is a real JPEG"         'is_jpeg "$OUTTXT"'
check "stderr is empty"               '[ -z "$ERRTXT" ]'
check "finished quickly (< 20 s)"     '[ $SECS -lt 20 ]'

echo "2. Clip shorter than the 10 s seek point (3 s)"
run "$MEDIA/short3s.mp4"
check "exit 0 and JPEG produced"      '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'
check "stderr is empty"               '[ -z "$ERRTXT" ]'

echo "3. Very short clip (5 frames, fewer than the 12 tiles)"
run "$MEDIA/five-frames.mp4"
check "exit 0 and JPEG produced"      '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'

echo "4. Container without a frame count (MPEG-TS)"
run "$MEDIA/nocount.ts"
check "exit 0 and JPEG produced"      '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'
check "stderr is empty"               '[ -z "$ERRTXT" ]'

echo "5. Still image"
run "$MEDIA/still.jpg"
check "exit 0 and JPEG produced"      '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'

echo "6. Name with spaces, ampersand and non-ASCII characters"
run "$MEDIA/with space & ünï.mp4"
check "exit 0 and JPEG produced"      '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'

echo "7. Same file name in two folders must not collide"
run "$MEDIA/a/clip.mp4"; first="$OUTTXT"; rc1=$RC
run "$MEDIA/b/clip.mp4"; second="$OUTTXT"; rc2=$RC
check "both succeed"                  '[ $rc1 -eq 0 ] && [ $rc2 -eq 0 ]'
check "output paths differ"           '[ -n "$first" ] && [ "$first" != "$second" ]'

echo "8. Missing file"
run "$MEDIA/does-not-exist.mp4"
check "exit 1"                        '[ $RC -eq 1 ]'
check "stdout empty"                  '[ -z "$OUTTXT" ]'
check "stderr empty (P5 forbids it)"  '[ -z "$ERRTXT" ]'

echo "9. No argument"
run
check "exit 1, stdout and stderr empty" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ]'

echo "10. Text file and empty file named like videos"
run "$MEDIA/notes.mp4"
check "text file: exit 1, stdout empty, stderr empty" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ]'
run "$MEDIA/empty.mov"
check "empty file: exit 1, stdout empty, stderr empty" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ]'

echo "11. Stdin held open by the caller (must not wait for it)"
# A FIFO whose writer never closes: reading from it would block until the writer exits.
mkfifo "$WORK/held-open"
sleep 30 > "$WORK/held-open" &
holder=$!
start=$SECONDS
OUTTXT=$("$SCRIPT" "$MEDIA/normal.mp4" 2>/dev/null < "$WORK/held-open")
RC=$?; SECS=$((SECONDS-start))
kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
check "returns without waiting on stdin (< 15 s)" '[ $SECS -lt 15 ] && [ $RC -eq 0 ]'

echo "12. Hung ffmpeg: watchdog must kill it and return"
FAKE="$WORK/fakebin"; mkdir -p "$FAKE"
cp "$BIN_DIR/ffprobe" "$FAKE/ffprobe"
printf '#!/bin/sh\nsleep 60\n' > "$FAKE/ffmpeg"; chmod +x "$FAKE/ffmpeg"
start=$SECONDS
OUTTXT=$(VID2MOS_BIN_DIR="$FAKE" VID2MOS_TIMEOUT=3 "$SCRIPT" "$MEDIA/normal.mp4" 2>"$WORK/stderr.txt")
RC=$?; SECS=$((SECONDS-start)); ERRTXT=$(cat "$WORK/stderr.txt")
check "exit 1, stdout empty, stderr empty" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ]'
check "returned within 12 s of a 3 s limit" '[ $SECS -le 12 ]'
check "no leftover fake ffmpeg process"     '! pgrep -f "$FAKE/ffmpeg" >/dev/null'

echo "13. Hung ffprobe: watchdog must kill it and the run must still end"
printf '#!/bin/sh\nsleep 60\n' > "$FAKE/ffprobe"; chmod +x "$FAKE/ffprobe"
cp "$FFMPEG" "$FAKE/ffmpeg"
start=$SECONDS
OUTTXT=$(VID2MOS_BIN_DIR="$FAKE" VID2MOS_PROBE_TIMEOUT=3 "$SCRIPT" "$MEDIA/normal.mp4" 2>"$WORK/stderr.txt")
RC=$?; SECS=$((SECONDS-start))
check "ends within 25 s (probe limit 3 s per call)" '[ $SECS -le 25 ]'
check "stderr empty"                                '[ ! -s "$WORK/stderr.txt" ]'
check "no leftover fake ffprobe process"            '! pgrep -f "$FAKE/ffprobe" >/dev/null'

echo "13b. ffmpeg limit scales with the file size (1.3.0)"
printf '#!/bin/sh\nsleep 60\n' > "$FAKE/ffmpeg"; chmod +x "$FAKE/ffmpeg"
cp "$BIN_DIR/ffprobe" "$FAKE/ffprobe"
SPARSE="$MEDIA/sparse-300mb.mov"
dd if=/dev/zero of="$SPARSE" bs=1 count=0 seek=300000000 2>/dev/null   # 300 MB, no disk used
start=$SECONDS
VID2MOS_BIN_DIR="$FAKE" VID2MOS_TIMEOUT_BASE=1 VID2MOS_TIMEOUT_RATE=100 "$SCRIPT" "$SPARSE" >/dev/null 2>&1
SECS=$((SECONDS-start))
check "300 MB at 100 MB/s on a 1 s base gets a 4 s limit" 'grep "sparse-300mb" "$WORK/vid2mos.log" | grep -q "TIMED OUT after 4s and was killed (limit for 0.3 GB"'
check "a timeout is not tried again without the seek"    '! grep "sparse-300mb" "$WORK/vid2mos.log" | grep -q "retry without seek"'
check "so it returns within one limit (< 12 s)"           '[ $SECS -lt 12 ]'
VID2MOS_BIN_DIR="$FAKE" VID2MOS_TIMEOUT_BASE=1 VID2MOS_TIMEOUT_RATE=1 VID2MOS_TIMEOUT_MAX=2 "$SCRIPT" "$SPARSE" >/dev/null 2>&1
check "the ceiling caps the scaled limit"                 'grep "sparse-300mb" "$WORK/vid2mos.log" | grep -q "TIMED OUT after 2s"'
VID2MOS_BIN_DIR="$FAKE" VID2MOS_TIMEOUT=2 VID2MOS_TIMEOUT_BASE=50 "$SCRIPT" "$SPARSE" >/dev/null 2>&1
check "VID2MOS_TIMEOUT still sets one fixed limit"        'grep "sparse-300mb" "$WORK/vid2mos.log" | grep -q "TIMED OUT after 2s and was killed (fixed limit"'
start=$SECONDS
VID2MOS_BIN_DIR="$FAKE" VID2MOS_TIMEOUT_BASE=1 "$SCRIPT" "$SPARSE" >/dev/null 2>&1
SECS=$((SECONDS-start))
check "default rate (1.4.3): 300 MB on a 1 s base gets 7 s" 'grep "sparse-300mb" "$WORK/vid2mos.log" | tail -n 1 | grep -q "TIMED OUT after 7s and was killed (limit for 0.3 GB"'
rm -f "$SPARSE"
echo "13b2. VID2MOS_TIMEOUT=none or 0 means no limit (1.4.3)"
printf '#!/bin/sh\nsleep 4\nexec "%s" "$@"\n' "$FFMPEG" > "$FAKE/ffmpeg"; chmod +x "$FAKE/ffmpeg"
for v in none 0; do
    OUTTXT=$(VID2MOS_BIN_DIR="$FAKE" VID2MOS_TIMEOUT=$v "$SCRIPT" "$MEDIA/normal.mp4" 2>/dev/null); RC=$?
    check "VID2MOS_TIMEOUT=$v: a slow ffmpeg still makes the preview" '[ $RC -eq 0 ] && [ -s "$OUTTXT" ]'
    check "VID2MOS_TIMEOUT=$v: logged as limit=none"                   'grep "normal.mp4" "$WORK/vid2mos.log" | grep " OK " | tail -n 1 | grep -q "limit=none input="'
done
st=$(VID2MOS_TIMEOUT=0 "$SCRIPT" --selftest 2>/dev/null)
check "selftest reports no limit"                         'printf "%s" "$st" | grep -q "^ffmpeg_timeout=none$"'
cp "$BIN_DIR/ffmpeg" "$FAKE/ffmpeg" 2>/dev/null || cp "$FFMPEG" "$FAKE/ffmpeg"
"$SCRIPT" "$MEDIA/normal.mp4" >/dev/null 2>&1
check "a small file keeps the 120 s base, logged on OK"   'grep "normal.mp4" "$WORK/vid2mos.log" | grep " OK " | tail -n 1 | grep -q "limit=120s input="'
st=$("$SCRIPT" --selftest 2>/dev/null)
check "selftest reports the scaled limit"                 'printf "%s" "$st" | grep -q "^ffmpeg_timeout=scaled 120s + 1s per 50 MB, max 7200s$"'

echo "13c. Fallback ffmpeg when the first has no decoder (1.4.0)"
NODEC="$WORK/nodecoder"; ALSOBAD="$WORK/alsobad"; mkdir -p "$NODEC" "$ALSOBAD"
# A first ffmpeg like Archiware's 7.1 meeting PNG video: it names the codec and exits 234.
printf '#!/bin/sh\necho "[vist#0:0/png @ 0x1] Decoding requested, but no decoder found for: png" >&2\nexit 234\n' > "$NODEC/ffmpeg"
printf '#!/bin/sh\necho "Invalid data found when processing input" >&2\nexit 1\n' > "$ALSOBAD/ffmpeg"
chmod +x "$NODEC/ffmpeg" "$ALSOBAD/ffmpeg"
cp "$BIN_DIR/ffprobe" "$NODEC/ffprobe"; cp "$BIN_DIR/ffprobe" "$ALSOBAD/ffprobe"
cp "$MEDIA/normal.mp4" "$MEDIA/fb-ok.mp4"
VID2MOS_BIN_DIR="$NODEC" VID2MOS_FALLBACK_BIN_DIR="$BIN_DIR" run "$MEDIA/fb-ok.mp4"
check "the fallback makes the preview: exit 0, one JPEG path" '[ $RC -eq 0 ] && is_one_line && is_jpeg "$OUTTXT"'
check "stderr is empty"                                      '[ -z "$ERRTXT" ]'
check "log names the codec and the ffmpeg it tries next"     'grep "fb-ok.mp4" "$WORK/vid2mos.log" | grep -q "no decoder for png in $NODEC/ffmpeg: trying $BIN_DIR/ffmpeg"'
check "the OK line says which ffmpeg made it"                'grep "fb-ok.mp4" "$WORK/vid2mos.log" | grep " OK " | grep -q "fallback=\"$BIN_DIR/ffmpeg\" codec=png input="'
cp "$MEDIA/normal.mp4" "$MEDIA/fb-old.mp4"
printf '#!/bin/sh\necho "Decoder (codec png) not found for input stream #0:0" >&2\nexit 1\n' > "$NODEC/ffmpeg"
VID2MOS_BIN_DIR="$NODEC" VID2MOS_FALLBACK_BIN_DIR="$BIN_DIR" run "$MEDIA/fb-old.mp4"
check "older ffmpeg wording is recognised too"               '[ $RC -eq 0 ] && grep "fb-old.mp4" "$WORK/vid2mos.log" | grep -q "no decoder for png"'
printf '#!/bin/sh\necho "[vist#0:0/png @ 0x1] Decoding requested, but no decoder found for: png" >&2\nexit 234\n' > "$NODEC/ffmpeg"
cp "$MEDIA/normal.mp4" "$MEDIA/fb-off.mp4"
VID2MOS_BIN_DIR="$NODEC" run "$MEDIA/fb-off.mp4"
check "fallback off: exit 1, no stdout, reason names the codec" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && grep "fb-off.mp4" "$WORK/vid2mos.log" | grep -q "FAIL .*ffmpeg has no decoder for png (rc=234), fallback off"'
cp "$MEDIA/normal.mp4" "$MEDIA/fb-none.mp4"
VID2MOS_BIN_DIR="$NODEC" VID2MOS_FALLBACK_BIN_DIR="$WORK/no-such-folder" run "$MEDIA/fb-none.mp4"
check "no fallback installed: the reason says where it looked" '[ $RC -eq 1 ] && grep "fb-none.mp4" "$WORK/vid2mos.log" | grep -q "no usable ffmpeg and ffprobe in $WORK/no-such-folder for "'
cp "$MEDIA/normal.mp4" "$MEDIA/fb-same.mp4"
VID2MOS_BIN_DIR="$NODEC" VID2MOS_FALLBACK_BIN_DIR="$NODEC" run "$MEDIA/fb-same.mp4"
check "first ffmpeg is the fallback folder: said so (1.4.2)"    '[ $RC -eq 1 ] && grep "fb-same.mp4" "$WORK/vid2mos.log" | grep -q "the fallback folder is P5'"'"'s own"'
VID2MOS_BIN_DIR="$BIN_DIR" VID2MOS_FFMPEG="$NODEC/ffmpeg" VID2MOS_FFPROBE="$BIN_DIR/ffprobe" VID2MOS_FALLBACK_BIN_DIR="$NODEC" run "$MEDIA/fb-same.mp4"
check "chosen ffmpeg is already the fallback: said so (1.4.2)"  '[ $RC -eq 1 ] && grep "fb-same.mp4" "$WORK/vid2mos.log" | grep -q "in $NODEC/ffmpeg, which is already the fallback"'
cp "$MEDIA/normal.mp4" "$MEDIA/fb-bad.mp4"
VID2MOS_BIN_DIR="$NODEC" VID2MOS_FALLBACK_BIN_DIR="$ALSOBAD" run "$MEDIA/fb-bad.mp4"
check "fallback fails too: exit 1, reason names both"        '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && grep "fb-bad.mp4" "$WORK/vid2mos.log" | grep -q "with the fallback $ALSOBAD/ffmpeg, after no decoder for png in $NODEC/ffmpeg"'
cp "$MEDIA/notes.mp4" "$MEDIA/fb-corrupt.mp4"
VID2MOS_FALLBACK_BIN_DIR="$ALSOBAD" run "$MEDIA/fb-corrupt.mp4"
check "any other failure does not try the fallback"          '[ $RC -eq 1 ] && ! grep "fb-corrupt.mp4" "$WORK/vid2mos.log" | grep -q "trying"'
st=$(VID2MOS_FALLBACK_BIN_DIR="$BIN_DIR" VID2MOS_BIN_DIR="$NODEC" "$SCRIPT" --selftest 2>/dev/null)
check "selftest names the fallback ffmpeg"                   'printf "%s" "$st" | grep -q "^fallback_ffmpeg=$BIN_DIR/ffmpeg$"'
st=$("$SCRIPT" --selftest 2>/dev/null)
check "selftest says when it is off, and still passes"       'printf "%s" "$st" | grep -q "^fallback_ffmpeg=off$" && printf "%s" "$st" | grep -q "^result=PASS$"'

echo "13d. A video track tag ffmpeg does not know (1.4.2)"
# A real MOV whose sample entry is renamed: ffmpeg then reports codec "none", as with Canon
# XF-AVC Intra rewrapped in MOV ("xfia"). Motion JPEG here (named by its tag alone, as H.264 is;
# MPEG-4 part 2 carries its own descriptor and stays recognised), so the decoder comes from the env.
gen "$MEDIA/tag-jpeg.mov" -f lavfi -i "testsrc=duration=20:size=640x360:rate=25" -c:v mjpeg -q:v 5 -pix_fmt yuvj420p
retag() { perl -0777 -pe "s/(stsd.{0,64}?)$2/\${1}$3/s" "$1"; }   # retag <file> <from> <to>
retag "$MEDIA/tag-jpeg.mov" jpeg zzzz > "$MEDIA/tag-zzzz.mov"
run "$MEDIA/tag-zzzz.mov"
check "unknown tag: exit 1, no stdout, no stderr"              '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ]'
check "unknown tag: the reason names the tag, not just none"   'grep "tag-zzzz.mov" "$WORK/vid2mos.log" | grep FAIL | grep -q "no decoder for none (video track tag zzzz not recognised)"'
VID2MOS_FORCE_DECODERS="abcd=h264 zzzz=mjpeg" run "$MEDIA/tag-zzzz.mov"
check "VID2MOS_FORCE_DECODERS names its decoder: exit 0, JPEG" '[ $RC -eq 0 ] && is_one_line && is_jpeg "$OUTTXT" && [ -z "$ERRTXT" ]'
check "the log says the tag was decoded as the named codec"    'grep "tag-zzzz.mov" "$WORK/vid2mos.log" | grep -q "track tag zzzz not recognised by .*: decoding it as mjpeg"'
check "the OK line names decoder and tag"                       'grep "tag-zzzz.mov" "$WORK/vid2mos.log" | grep " OK " | grep -q "decoder=mjpeg tag=zzzz input="'
VID2MOS_FORCE_DECODERS="zzzz=h264" run "$MEDIA/tag-zzzz.mov"
check "a wrong forced decoder fails and says so"               '[ $RC -eq 1 ] && grep "tag-zzzz.mov" "$WORK/vid2mos.log" | grep FAIL | tail -n 1 | grep -q "decoding track tag zzzz as h264"'
VID2MOS_FORCE_DECODERS="zzzz=mjpeg;touch\${IFS}$WORK/injected" run "$MEDIA/tag-zzzz.mov"
check "a decoder name is letters, digits and _ only"           '[ $RC -eq 1 ] && [ ! -e "$WORK/injected" ]'
if "$FFMPEG" -hide_banner -encoders 2>/dev/null | grep -qE " (libx264|h264_videotoolbox) "; then
    enc=libx264; "$FFMPEG" -hide_banner -encoders 2>/dev/null | grep -q " libx264 " || enc=h264_videotoolbox
    gen "$MEDIA/tag-avc1.mov" -f lavfi -i "testsrc=duration=20:size=640x360:rate=25" -c:v "$enc" -pix_fmt yuv420p
    retag "$MEDIA/tag-avc1.mov" avc1 xfia > "$MEDIA/tag-xfia.mov"
    run "$MEDIA/tag-xfia.mov"
    check "xfia (Canon XF-AVC in MOV) is decoded as h264 built in" '[ $RC -eq 0 ] && is_jpeg "$OUTTXT" && grep "tag-xfia.mov" "$WORK/vid2mos.log" | grep " OK " | grep -q "decoder=h264 tag=xfia"'
else
    echo "  SKIP  xfia built-in (this ffmpeg has no H.264 encoder to make the sample; run with --bin-dir /usr/local/bin)"
fi

echo "14. Logging"
check "log file written"                    '[ -s "$WORK/vid2mos.log" ]'
check "log records the host name"           'grep -q "host=$(hostname -s)" "$WORK/vid2mos.log"'
check "log has OK and FAIL lines"           'grep -q " OK " "$WORK/vid2mos.log" && grep -q " FAIL " "$WORK/vid2mos.log"'
check "log names the input file"            'grep -q "does-not-exist.mp4" "$WORK/vid2mos.log"'
check "every run logs a START line"        '[ "$(grep -c " START " "$WORK/vid2mos.log")" -ge 10 ]'
check "timestamp has date, time, seconds and UTC offset" 'grep -Eq "^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2} [+-][0-9]{4} host=" "$WORK/vid2mos.log"'
check "hung ffmpeg is logged as TIMED OUT"  'grep -q "TIMED OUT" "$WORK/vid2mos.log"'
check "corrupt file is NOT logged as a timeout" '! grep "notes.mp4" "$WORK/vid2mos.log" | grep -q "TIMED OUT"'
check "corrupt file is logged as an ffmpeg failure" 'grep "notes.mp4" "$WORK/vid2mos.log" | grep -q "ffmpeg failed\|no preview produced"'

echo "15. Log summary tool"
SUM="$HERE/vid2mos-log-summary.sh"
if [ -x "$SUM" ]; then
    cp "$WORK/vid2mos.log" "$WORK/sum.log"
    echo "2026-11-22 10:00:00 -0700 host=testhost user=root pid=99999 START input=\"/x/never-finished.mov\" script=s bin=b" >> "$WORK/sum.log"
    summary=$("$SUM" "$WORK/sum.log" 2>&1)
    check "summary lists this host with OK and FAIL counts" 'printf "%s" "$summary" | grep -q "$(hostname -s)"'
    check "summary reports an unfinished run"               'printf "%s" "$summary" | grep -q "never finished (hung, killed, or still running): [1-9]"'
    check "summary shows the unfinished input"              'printf "%s" "$summary" | grep -q "never-finished.mov"'
    check "summary shows the hung-ffmpeg timeout"           'printf "%s" "$summary" | grep -q "TIMED OUT"'
    # pid reuse: an earlier START that never finished must not be hidden by a later run with the same pid
    printf '%s\n' \
      "2026-11-20 09:00:00 -0700 host=testhost user=root pid=4242 START input=\"/x/hung-on-day1.mov\" script=s bin=b" \
      "2026-11-22 09:00:00 -0700 host=testhost user=root pid=4242 START input=\"/x/fine-on-day3.mov\" script=s bin=b" \
      "2026-11-22 09:00:01 -0700 host=testhost user=root pid=4242 OK (1s) frames=1 via=nb_frames interval=1 input=\"/x/fine-on-day3.mov\" output=\"o\"" > "$WORK/reuse.log"
    reuse=$("$SUM" "$WORK/reuse.log" 2>&1)
    check "pid reuse does not hide an earlier unfinished run" 'printf "%s" "$reuse" | grep -q "hung-on-day1.mov"'
    check "a finished run is not reported as unfinished"      '! printf "%s" "$reuse" | grep -q "fine-on-day3.mov\" script"'
else
    bad "vid2mos-log-summary.sh not found beside the test script"
fi

echo "16. Daily log files and pruning"
LD="$WORK/logs"; mkdir -p "$LD"
touch -t 202601010000 "$LD/vid2mos-2026-01-01.log"                       # far older than 30 days
recent=$(date -v-5d +%Y-%m-%d); touch "$LD/vid2mos-$recent.log"          # 5 days old: must stay
env -u VID2MOS_LOG VID2MOS_LOG_DIR="$LD" "$SCRIPT" "$MEDIA/normal.mp4" >/dev/null 2>&1
today="$LD/vid2mos-$(date +%Y-%m-%d).log"
check "today's file is vid2mos-YYYY-MM-DD.log"    '[ -s "$today" ]'
check "log lines went to the daily file"           'grep -q " OK " "$today"'
check "file older than 30 days was pruned"         '[ ! -e "$LD/vid2mos-2026-01-01.log" ]'
check "recent daily file was kept"                 '[ -e "$LD/vid2mos-$recent.log" ]'
if [ -x "$SUM" ]; then
    summary=$("$SUM" "$LD" 2>&1)
    check "summary reads a folder of daily logs"   'printf "%s" "$summary" | grep -q "$(hostname -s)"'
fi

echo
echo "Shared log copy, --version, --selftest"
SH="$WORK/shared"; mkdir -p "$SH"
HN=$(hostname -s)
VID2MOS_SHARED_DIR="$SH" run "$MEDIA/short3s.mp4"
sf="$SH/vid2mos-$HN-$(date +%Y-%m-%d).log"
for _ in 1 2 3 4 5 6; do [ -s "$sf" ] && grep -q " OK " "$sf" && break; sleep 0.5; done
check "shared file is vid2mos-<host>-YYYY-MM-DD.log" '[ -s "$sf" ]'
check "shared copy holds START and OK"               'grep -q " START " "$sf" && grep -q " OK " "$sf"'
check "run is unchanged: one-line JPEG path, no stderr" 'is_one_line && is_jpeg "$OUTTXT" && [ -z "$ERRTXT" ]'
check "shared lines match the local log"             '[ "$(grep -c "pid=" "$sf")" -le "$(grep -c "pid=" "$WORK/vid2mos.log")" ] && grep -q "$(sed -n "s/.*pid=\([0-9]*\) .*/\1/p" "$sf" | tail -1)" "$WORK/vid2mos.log"'

VID2MOS_SHARED_DIR="$WORK/no-such-share" run "$MEDIA/short3s.mp4"
check "missing shared folder never fails the run"    '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'
check "missing shared folder adds no stderr"         '[ -z "$ERRTXT" ]'
check "missing shared folder is not created"         '[ ! -e "$WORK/no-such-share" ]'

chmod 555 "$SH"
VID2MOS_SHARED_DIR="$SH" run "$MEDIA/short3s.mp4"
chmod 755 "$SH"
check "read-only shared folder never fails the run"  '[ $RC -eq 0 ] && is_jpeg "$OUTTXT" && [ -z "$ERRTXT" ]'

# A stalled share must not delay the run: a FIFO with no reader blocks any write to it.
mkdir -p "$WORK/stuck"; mkfifo "$WORK/stuck/vid2mos-$HN-$(date +%Y-%m-%d).log"
VID2MOS_SHARED_DIR="$WORK/stuck" run "$MEDIA/short3s.mp4"
check "blocked shared write does not delay the run"  '[ $RC -eq 0 ] && [ "$SECS" -le 5 ] && is_jpeg "$OUTTXT"'
pkill -f "vid2mos-$HN-$(date +%Y-%m-%d).log" 2>/dev/null
exec 9<>"$WORK/stuck/vid2mos-$HN-$(date +%Y-%m-%d).log"; exec 9>&-   # release any stuck writers

check "--version prints the version"                 '"$SCRIPT" --version | grep -Eq "^vid2mos-hardened [0-9]+\.[0-9]+\.[0-9]+$"'
: > "$WORK/vid2mos.log"
st=$("$SCRIPT" --selftest "$MEDIA/normal.mp4" 2>&1); strc=$?
check "--selftest passes on a healthy machine"       '[ $strc -eq 0 ] && printf "%s" "$st" | grep -q "^result=PASS$"'
check "--selftest reports key=value lines"           'printf "%s" "$st" | grep -q "^ffmpeg=ok$" && printf "%s" "$st" | grep -q "^source_readable=ok$"'
check "--selftest writes no log line"                '[ ! -s "$WORK/vid2mos.log" ]'
st=$("$SCRIPT" --selftest "$MEDIA/does-not-exist.mp4" 2>&1); strc=$?
check "--selftest fails on an unreadable source"     '[ $strc -eq 1 ] && printf "%s" "$st" | grep -q "^source_readable=FAIL$" && printf "%s" "$st" | grep -q "^result=FAIL$"'
st=$(VID2MOS_BIN_DIR="$WORK/none" "$SCRIPT" --selftest 2>&1); strc=$?
check "--selftest fails when ffmpeg is missing"      '[ $strc -eq 1 ] && printf "%s" "$st" | grep -q "^ffmpeg=FAIL$"'
st=$(VID2MOS_SHARED_DIR="$WORK/no-such-share" "$SCRIPT" --selftest 2>&1); strc=$?
check "--selftest fails on an unwritable shared dir" '[ $strc -eq 1 ] && printf "%s" "$st" | grep -q "^shared_dir_writable=FAIL$"'

st=$("$SCRIPT" --selftest 2>&1)
check "--selftest names the ffmpeg version"          'printf "%s" "$st" | grep -q "^ffmpeg_version=ffmpeg version "'
check "--selftest names the exact binaries"          'printf "%s" "$st" | grep -q "^ffmpeg_path=$BIN_DIR/ffmpeg$"'

echo
echo "Symbolic links are not previewed (1.2.1)"
ln -s "$MEDIA/normal.mp4" "$MEDIA/link.mp4"
ln -s "$MEDIA/gone.mp4" "$MEDIA/broken-link.mp4"
: > "$WORK/vid2mos.log"
run "$MEDIA/link.mp4"
check "a link fails at once, stdout and stderr empty"   '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ] && [ $SECS -le 2 ]'
check "the reason names the symbolic link"               'grep "link.mp4" "$WORK/vid2mos.log" | grep -q "FAIL .*source is a symbolic link, not previewed"'
run "$MEDIA/broken-link.mp4"
check "a broken link gets the same reason"               '[ $RC -eq 1 ] && grep "broken-link.mp4" "$WORK/vid2mos.log" | grep -q "symbolic link"'
VID2MOS_FOLLOW_SYMLINKS=1 run "$MEDIA/link.mp4"
check "VID2MOS_FOLLOW_SYMLINKS=1 previews the target"    '[ $RC -eq 0 ] && is_jpeg "$OUTTXT"'
rm -f "$MEDIA/link.mp4" "$MEDIA/broken-link.mp4"

echo
echo "Synology @eaDir thumbnails are not previewed (1.4.4)"
mkdir -p "$MEDIA/@eaDir/normal.mp4"; cp "$MEDIA/normal.mp4" "$MEDIA/@eaDir/normal.mp4/SYNOVIDEO_VIDEO_SCREENSHOT.mp4"
: > "$WORK/vid2mos.log"
run "$MEDIA/@eaDir/normal.mp4/SYNOVIDEO_VIDEO_SCREENSHOT.mp4"
check "an @eaDir file fails at once, stdout and stderr empty" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ] && [ $SECS -le 2 ]'
check "the reason names @eaDir"                          'grep -q "FAIL .*source is in a Synology @eaDir folder, not previewed" "$WORK/vid2mos.log"'
rm -rf "$MEDIA/@eaDir"

echo
echo "Files that cannot have a preview are named, and not tried twice (1.4.1)"
: > "$MEDIA/empty.mov"; : > "$WORK/vid2mos.log"
VID2MOS_BIN_DIR="$ALSOBAD" run "$MEDIA/empty.mov"
check "an empty file fails at once, stdout and stderr empty" '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && [ -z "$ERRTXT" ] && [ $SECS -le 2 ]'
check "the reason says it is empty"                       'grep "empty.mov" "$WORK/vid2mos.log" | grep -q "FAIL .*source is empty (0 bytes), not previewed"'
check "ffmpeg is never started for it"                    '! grep "empty.mov" "$WORK/vid2mos.log" | grep -q "retry without\|ffmpeg failed"'
ln -s "$MEDIA/empty.mov" "$MEDIA/empty-link.mov"; run "$MEDIA/empty-link.mov"
check "a link to an empty file is still a link"           'grep "empty-link.mov" "$WORK/vid2mos.log" | grep -q "FAIL .*symbolic link"'
gen "$MEDIA/whole.mov" -f lavfi -i testsrc=s=1280x720:r=25:d=20 -c:v mpeg4 -b:v 8M
head -c 200000 "$MEDIA/whole.mov" > "$MEDIA/cut.mov"; run "$MEDIA/cut.mov"
check "a movie with no header fails, stdout empty"        '[ $RC -eq 1 ] && [ -z "$OUTTXT" ]'
check "...as ffmpeg invalid data (rc=183)"                'grep "cut.mov" "$WORK/vid2mos.log" | grep -q "FAIL .*ffmpeg failed (rc=183)"'
check "...and is not tried a second time"                 '! grep "cut.mov" "$WORK/vid2mos.log" | grep -q "retry without seek"'
LATER="$WORK/later"; mkdir -p "$LATER"; cp "$BIN_DIR/ffprobe" "$LATER/ffprobe"
printf '#!/bin/sh\ncase "$*" in *" -ss "*) echo "Error while decoding: Invalid data found when processing input" >&2; exit 183;; esac\nexec "%s" "$@"\n' "$FFMPEG" > "$LATER/ffmpeg"; chmod +x "$LATER/ffmpeg"
VID2MOS_BIN_DIR="$LATER" run "$MEDIA/whole.mov"
check "bad data after the seek is still tried without it" '[ $RC -eq 0 ] && is_jpeg "$OUTTXT" && grep "whole.mov" "$WORK/vid2mos.log" | grep -q "retry without seek rc=183"'
gen "$MEDIA/sound.mov" -f lavfi -i sine=d=12 -c:a pcm_s16le; run "$MEDIA/sound.mov"
check "a sound-only movie says so, stdout empty"          '[ $RC -eq 1 ] && [ -z "$OUTTXT" ] && grep "sound.mov" "$WORK/vid2mos.log" | grep -q "FAIL .*no video stream (sound only), not previewed"'
rm -f "$MEDIA/empty.mov" "$MEDIA/empty-link.mov" "$MEDIA/whole.mov" "$MEDIA/cut.mov" "$MEDIA/sound.mov"

echo
echo "Size rotation keeps every rotation (1.2.0)"
RL="$WORK/rot.log"
for _ in 1 2 3; do VID2MOS_LOG="$RL" VID2MOS_LOG_MAX_BYTES=100 "$SCRIPT" "$MEDIA/short3s.mp4" >/dev/null 2>&1; done
check "rotations are numbered .1, .2 and none is overwritten" '[ -s "$RL.1" ] && [ -s "$RL.2" ] && [ -s "$RL" ]'
check "every run's OK line survives the rotations"            '[ "$(cat "$RL" "$RL".* | grep -c " OK ")" -eq 3 ]'

echo
echo "Separate ffmpeg and ffprobe (1.2.0)"
FK="$WORK/fakeffmpeg"; mkdir -p "$FK"
printf '#!/bin/sh\necho "fake ffmpeg: Invalid argument" >&2\nexit 234\n' > "$FK/ffmpeg"; chmod +x "$FK/ffmpeg"
: > "$WORK/vid2mos.log"
VID2MOS_FFMPEG="$FK/ffmpeg" run "$MEDIA/normal.mp4"
check "VID2MOS_FFMPEG is used instead of the folder"  '[ $RC -eq 1 ] && grep -q "ffmpeg failed (rc=234)" "$WORK/vid2mos.log"'
check "START line names the ffmpeg and ffprobe used"  'grep " START " "$WORK/vid2mos.log" | grep -q "ffmpeg=\"$FK/ffmpeg\" ffprobe=\"$BIN_DIR/ffprobe\""'
check "failure leaves ffmpeg stderr in the log file"   'f=$(sed -n "s/.* see \(.*\.log\) input=.*/\1/p" "$WORK/vid2mos.log" | tail -1); [ -n "$f" ] && grep -q "Invalid argument" "$f"'
VID2MOS_BIN_DIR="$WORK/none" VID2MOS_FFMPEG="$BIN_DIR/ffmpeg" VID2MOS_FFPROBE="$BIN_DIR/ffprobe" run "$MEDIA/normal.mp4"
check "both overrides work with no bin folder at all" '[ $RC -eq 0 ] && is_jpeg "$OUTTXT" && [ -z "$ERRTXT" ]'
st=$(VID2MOS_FFPROBE="$WORK/none/ffprobe" "$SCRIPT" --selftest 2>&1); strc=$?
check "--selftest checks the overridden ffprobe"      '[ $strc -eq 1 ] && printf "%s" "$st" | grep -q "^ffprobe=FAIL$"'

echo
echo "Test mode (1.2.0)"
TM="$WORK/tm"; mkdir -p "$TM/daily" "$TM/shared" "$TM/out"
tlog="$TM/out/vid2mos-test-$(date +%Y-%m-%d).log"
OUTTXT=$(env -u VID2MOS_LOG VID2MOS_LOG_DIR="$TM/daily" VID2MOS_SHARED_DIR="$TM/shared" VID2MOS_TMP="$TM/out" \
    "$SCRIPT" --test "$MEDIA/normal.mp4" 2>"$WORK/stderr.txt" < /dev/null); RC=$?; ERRTXT=$(cat "$WORK/stderr.txt")
sleep 1
check "--test: same contract (one JPEG path, no stderr)" '[ $RC -eq 0 ] && is_one_line && is_jpeg "$OUTTXT" && [ -z "$ERRTXT" ]'
check "--test: nothing in the daily log folder"         '[ -z "$(ls -A "$TM/daily")" ]'
check "--test: nothing in the shared folder"            '[ -z "$(ls -A "$TM/shared")" ]'
check "--test: log is beside the output, tagged"        'grep -q "user=[^ ]* mode=test pid=[0-9]* START " "$tlog" && grep -q "mode=test pid=[0-9]* OK " "$tlog"'
check "--test: an untagged reader does not see a run"   '! grep -Eq "user=[^ ]+ pid=[0-9]+ (START|OK|FAIL)" "$tlog"'
rm -f "$tlog"
OUTTXT=$(env -u VID2MOS_LOG VID2MOS_MODE=test VID2MOS_LOG_DIR="$TM/daily" VID2MOS_TMP="$TM/out" \
    "$SCRIPT" "$MEDIA/short3s.mp4" 2>/dev/null < /dev/null); RC=$?
check "VID2MOS_MODE=test works like --test"             '[ $RC -eq 0 ] && is_jpeg "$OUTTXT" && grep -q "mode=test" "$tlog" && [ -z "$(ls -A "$TM/daily")" ]'
OUTTXT=$(VID2MOS_LOG="$TM/pinned.log" "$SCRIPT" --test -v "$MEDIA/short3s.mp4" 2>"$WORK/stderr.txt" < /dev/null); RC=$?
check "--test -v: pinned log honoured, -v echoes"       '[ $RC -eq 0 ] && grep -q "mode=test" "$TM/pinned.log" && grep -q "mode=test" "$WORK/stderr.txt"'
OUTTXT=$(env -u VID2MOS_TMP -u VID2MOS_LOG "$SCRIPT" --test "$MEDIA/short3s.mp4" 2>/dev/null < /dev/null); RC=$?
check "--test: default output folder is per user"       '[ $RC -eq 0 ] && case "$OUTTXT" in /tmp/vid2mos-test-$(id -un)/*) true;; *) false;; esac'
[ -n "$OUTTXT" ] && rm -f "$OUTTXT"
if [ -x "$SUM" ]; then
    summary=$("$SUM" "$TM/pinned.log" 2>&1)
    check "log summary skips test lines"                '! printf "%s" "$summary" | grep -q "^$(hostname -s) "'
fi

echo
echo "batch-vid2mos.sh stays out of the daily log"
BATCH="$HERE/batch-vid2mos.sh"
if [ -x "$BATCH" ]; then
    BM="$WORK/batch"; mkdir -p "$BM/media" "$BM/daily"
    cp "$MEDIA/normal.mp4" "$MEDIA/short3s.mp4" "$BM/media/"
    mkdir -p "$BM/media/@eaDir"; cp "$MEDIA/normal.mp4" "$BM/media/@eaDir/thumb.mp4"
    out=$(env -u VID2MOS_LOG VID2MOS_LOG_DIR="$BM/daily" VID2MOS_SHARED_DIR="$TM/shared" \
        "$BATCH" "$BM/media" --script "$SCRIPT" --bin-dir "$BIN_DIR" --report "$BM/r.tsv" 2>&1); brc=$?
    check "batch passes on good media, skips @eaDir"                '[ $brc -eq 0 ] && [ "$(grep -c . "$BM/r.tsv")" -eq 3 ]'
    check "batch writes its own tagged log"             '[ "$(grep -c "mode=test pid=[0-9]* OK " "$BM/r.log")" -eq 2 ]'
    check "batch leaves daily and shared folders empty" '[ -z "$(ls -A "$BM/daily")" ] && [ -z "$(ls -A "$TM/shared")" ]'
    out=$(env -u VID2MOS_LOG "$BATCH" "$BM/media" --script "$SCRIPT" --ffmpeg "$FK/ffmpeg" --report "$BM/f.tsv" 2>&1); brc=$?
    check "batch --ffmpeg uses that ffmpeg"             '[ $brc -ne 0 ] && grep -q "rc=234" "$BM/f.log"'
    out=$("$BATCH" "$BM/media" --ffmpeg relative/ffmpeg 2>&1); brc=$?
    check "batch rejects a relative --ffmpeg"           '[ $brc -eq 2 ]'
fi

echo
echo "vid2mos-test-runner.sh (retry failed files)"
RUNNER="$HERE/vid2mos-test-runner.sh"
if [ -x "$RUNNER" ]; then
    RD="$WORK/runner"; mkdir -p "$RD/media"
    cp "$MEDIA/normal.mp4" "$RD/media/it's here.mp4"
    ln -s "$RD/media/it's here.mp4" "$RD/media/link.mp4"
    printf '#!/bin/sh\nsleep 30\n' > "$RD/slow"; chmod +x "$RD/slow"
    printf '%s\n' "$RD/media/it's here.mp4" "$RD/media/link.mp4" "$RD/media/gone.mp4" > "$RD/list"
    "$RUNNER" --run-dir "$RD/a" --list "$RD/list" --mode fallback --script "$SCRIPT" \
        --toolchain "Fake=$FK/ffmpeg:$BIN_DIR/ffprobe" --toolchain "Real=$BIN_DIR/ffmpeg:$BIN_DIR/ffprobe" --keep-jpegs > /dev/null 2>&1; rrc=$?
    check "runner finishes and says done"                '[ $rrc -eq 0 ] && grep -q "^done 3 3" "$RD/a/state" && [ ! -e "$RD/a/current" ]'
    check "a failing ffmpeg falls back to the next"      'awk -F"\t" "\$2==\"Fake\" && \$3==\"fail\"" "$RD/a/results.tsv" | grep -q "rc=234" && awk -F"\t" "\$2==\"Real\" && \$3==\"ok\"" "$RD/a/results.tsv" | grep -q .'
    check "the failure keeps its ffmpeg log"             '[ -s "$RD/a/ffmpeg/1-Fake.log" ]'
    check "the preview is kept and is a JPEG"            'j=$(awk -F"\t" "\$3==\"ok\" {print \$7}" "$RD/a/results.tsv"); [ "$(head -c 2 "$j" | xxd -p)" = "ffd8" ]'
    check "links and missing files are reported, not run" 'awk -F"\t" "{print \$3}" "$RD/a/results.tsv" | grep -q symlink && awk -F"\t" "{print \$3}" "$RD/a/results.tsv" | grep -q missing'
    check "the run logs in test mode, to its own log"    'grep -q "mode=test pid=[0-9]* OK " "$RD/a/run.log"'
    "$RUNNER" --run-dir "$RD/b" --list "$RD/list" --script "$SCRIPT" --toolchain "Slow=$RD/slow:$BIN_DIR/ffprobe" --timeout 2 > /dev/null 2>&1
    check "--timeout reaches the script"                 'grep -q "TIMED OUT after 2s" "$RD/b/results.tsv"'
    "$RUNNER" --run-dir "$RD/c" --list "$RD/list" --script "$SCRIPT" --toolchain "Slow=$RD/slow:$BIN_DIR/ffprobe" --timeout 60 > /dev/null 2>&1 & rp=$!
    sleep 3
    check "the file in progress is named in current"     'awk -F"\t" "\$2==\"Slow\" && \$3 ~ /^[0-9]+\$/" "$RD/c/current" | grep -q "here.mp4"'
    kill -TERM $rp; wait $rp 2>/dev/null; sleep 1
    check "stopping marks the run and kills its ffmpeg"  'grep -q "^stopped" "$RD/c/state" && ! pgrep -f "$RD/slow" > /dev/null'
    "$RUNNER" --run-dir "$RD/d" --list "$RD/list" --script "$SCRIPT" --toolchain "Bad=relative/ffmpeg:/x" > /dev/null 2>&1; rrc=$?
    check "a relative toolchain path is refused"         '[ $rrc -eq 2 ] && grep -q "^error" "$RD/d/state"'
    retag "$MEDIA/tag-jpeg.mov" jpeg zzzz > "$RD/media/tagged.mov"
    printf '%s\n' "$RD/media/tagged.mov" > "$RD/list2"
    "$RUNNER" --run-dir "$RD/e" --list "$RD/list2" --script "$SCRIPT" > /dev/null 2>&1
    check "an unmapped tag reads unknown (zzzz)"         'awk -F"\t" "NR>1 {print \$10}" "$RD/e/results.tsv" | grep -qx "unknown (zzzz)"'
    VID2MOS_FORCE_DECODERS="zzzz=mjpeg" "$RUNNER" --run-dir "$RD/f" --list "$RD/list2" --script "$SCRIPT" > /dev/null 2>&1
    check "a mapped tag reads mjpeg (zzzz) and decodes"  'awk -F"\t" "NR>1 {print \$10, \$3}" "$RD/f/results.tsv" | grep -qx "mjpeg (zzzz) ok"'
fi

echo
echo "size-survey.sh"
SURVEY="$HERE/size-survey.sh"
if [ -x "$SURVEY" ]; then
    SV="$WORK/survey"; mkdir -p "$SV/m/Lib.fcpbundle/E"
    cp "$MEDIA/normal.mp4" "$SV/m/a.mp4"; mkdir "$SV/m/@eaDir"; cp "$MEDIA/normal.mp4" "$SV/m/@eaDir/t.mp4"; ln -s "$SV/m/a.mp4" "$SV/m/@eaDir/t.mov"; mkfile -n 3m "$SV/m/Lib.fcpbundle/E/big.MOV"; ln -s "$SV/m/a.mp4" "$SV/m/l.mov"
    out=$("$SURVEY" "$SV/m" --report "$SV/r.tsv" --rate 1 --timeout 2 2>&1); src=$?
    check "survey counts files, not links or @eaDir"            '[ $src -eq 0 ] && printf "%s" "$out" | grep -q "^Video files     : 2" && printf "%s" "$out" | grep -q "^Symbolic links  : 1"'
    check "survey flags files inside a library"          'printf "%s" "$out" | grep -q "^Inside .fcpbundle: 1"'
    check "survey counts files too big for the timeout"  'printf "%s" "$out" | grep -q "1 file(s) take longer than the 2s timeout"'
    check "survey report has one row per file"           '[ "$(grep -c . "$SV/r.tsv")" -eq 3 ]'
    perl -e 'alarm 10; exec @ARGV' "$SURVEY" "$SV/m" --report > /dev/null 2>&1; src=$?
    check "survey refuses an option with no value"       '[ $src -eq 2 ]'
fi

echo
echo "type-survey.sh"
TYPES="$HERE/type-survey.sh"
if [ -x "$TYPES" ]; then
    TV="$WORK/types"; mkdir -p "$TV/m/Lib.fcpbundle/E" "$TV/empty" "$TV/fake" "$TV/one"
    gen "$TV/m/Été.MOV"   -f lavfi -i testsrc=duration=3:size=160x120:rate=10 -c:v mpeg4
    gen "$TV/m/short.avi" -f lavfi -i testsrc=duration=0.5:size=160x120:rate=10 -c:v mjpeg
    gen "$TV/m/sound.mts" -f lavfi -i sine=duration=2 -c:a mp2 -f mpegts
    gen "$TV/m/v.mxf"     -f lavfi -i testsrc=duration=2:size=160x120:rate=25 -c:v mpeg2video
    gen "$TV/m/a.mxf"     -f lavfi -i sine=duration=2:sample_rate=48000 -c:a pcm_s16le -f mov   # ffmpeg writes no sound-only MXF; the probe reads content, not names
    mkfile 1m "$TV/m/zeros.r3d"
    : > "$TV/m/empty.flv"; echo x > "$TV/m/Lib.fcpbundle/E/n.txt"; echo x > "$TV/m/._side.mov"
    ln -s "$TV/m/short.avi" "$TV/m/link.avi"; ln -s "$TV/m" "$TV/link"; : > "$TV/empty/a.mov"
    tsv() { "$TYPES" "$@" --p5-bin "$BIN_DIR" --custom-bin "$BIN_DIR" 2>&1; }
    row() { printf '%s\n' "$out" | sed -n '/Compatibility/,$p' | grep "^$1 " | grep -q -- "$2"; }
    out=$(tsv "$TV/m" --probe --report "$TV/r.tsv"); src=$?
    check "types counts files, not links or ._ files"    '[ $src -eq 0 ] && printf "%s" "$out" | grep -q "^Total files: 8 .*skipped: 1$"'
    check "types folds case and flags library files"     'grep -q "^mov	typical	1	" "$TV/r.tsv" && grep -q "^txt	.*	1$" "$TV/r.tsv"'
    check "types: a readable movie is ADD"               'row mov "1/1 .*ADD (P5 ok)"'
    check "types: a clip under 1 s is ADD"               'row avi "1/1 .*ADD (P5 ok)"'
    check "types: sound only is NO_VIDEO_STREAM"         'row mts NO_VIDEO_STREAM'
    check "types: video and sound-only mix says skip"    'row mxf "1/2 .*ADD (skip no-video)"'
    check "types: an unreadable file is UNSUPPORTED"     'row r3d UNSUPPORTED'
    check "types: ...and is not called audio-only"       'printf "%s\n" "$out" | grep "audio/data-only" | grep -qv "\.r3d" && printf "%s\n" "$out" | grep "cannot read" | grep -q "\.r3d"'
    check "types: 0-byte files are EMPTY, not judged"    'row flv "EMPTY" && ! printf "%s\n" "$out" | grep "Unsupported by" | grep -q flv'
    out=$(tsv "$TV/empty" --probe --report "$TV/e.tsv"); src=$?
    check "types: only empty files gives no error"       '[ $src -eq 0 ] && row mov EMPTY && ! printf "%s" "$out" | grep -q "No such file"'
    out=$(tsv "$TV/link" --report "$TV/l.tsv")
    check "types: the folder may be a symbolic link"     'printf "%s" "$out" | grep -q "^Total files: 8 "'
    out=$(tsv "$TV/one" --report "$TV/one/in.tsv")
    check "types: its own report is not counted"         '[ -s "$TV/one/in.tsv" ] && printf "%s" "$out" | grep -q "^Total files: 0 "'
    perl -e 'alarm 10; exec @ARGV' "$TYPES" "$TV/m" --report > /dev/null 2>&1; src=$?
    check "types refuses an option with no value"        '[ $src -eq 2 ]'
    out=$(tsv "$TV/m" --report "$TV/nowhere/r.tsv"); src=$?
    check "types refuses a report it cannot write"       '[ $src -eq 2 ] && printf "%s" "$out" | grep -q "^cannot write the report"'
    printf '#!/bin/bash\nexec sleep 100\n' > "$TV/fake/ffprobe"; cp "$TV/fake/ffprobe" "$TV/fake/ffmpeg"; chmod +x "$TV/fake/"*
    rm -f "$TV/one/in.tsv"; cp "$TV/m/short.avi" "$TV/one/"
    out=$("$TYPES" "$TV/one" --probe --p5-bin "$TV/fake" --custom-bin "$BIN_DIR" --report "$TV/t.tsv" 2>&1)
    check "types: a P5 timeout is named, not no-video"   'row avi "ADD via custom (P5 timed out)" && ! printf "%s" "$out" | grep -q "audio/data-only"'
    out=$("$TYPES" "$TV/one" --probe --p5-bin "$TV/fake" --custom-bin "$TV/none" --report "$TV/t.tsv" 2>&1)
    check "types: only timeouts is not judged"           'row avi "TIMED OUT (not judged)"'
fi

echo
echo "prepare-client.sh"
PREP="$HERE/prepare-client.sh"
if [ -x "$PREP" ]; then
    PD="$WORK/prep"; mkdir -p "$PD"
    out=$("$PREP" --check --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" 2>&1); prc=$?
    check "--check changes nothing and reports FIX"       '[ ! -e "$PD/inst.sh" ] && [ $prc -eq 1 ] && printf "%s" "$out" | grep -q "FIX   not installed"'
    out=$("$PREP" --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" --source "$MEDIA/normal.mp4" 2>&1); prc=$?
    check "install succeeds and says Ready"               '[ $prc -eq 0 ] && printf "%s" "$out" | grep -q "^Ready\."'
    check "a fresh install prints no FIX line"            '! printf "%s" "$out" | grep -q "FIX"'
    check "installed copy is identical and executable"    'cmp -s "$HERE/vid2mos-hardened.sh" "$PD/inst.sh" && [ -x "$PD/inst.sh" ]'
    check "installed mode is 755"                         '[ "$(stat -f %Lp "$PD/inst.sh")" = "755" ]'
    check "source path was checked"                       'printf "%s" "$out" | grep -q "source_readable=ok"'
    out=$("$PREP" --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" 2>&1); prc=$?
    check "second run is idempotent (already current)"    '[ $prc -eq 0 ] && printf "%s" "$out" | grep -q "is current" && [ ! -e "$PD/inst.sh.previous" ]'
    echo "# local edit" >> "$PD/inst.sh"
    out=$("$PREP" --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" 2>&1); prc=$?
    check "a different installed copy is replaced"        '[ $prc -eq 0 ] && cmp -s "$HERE/vid2mos-hardened.sh" "$PD/inst.sh"'
    check "replacing says so, without a FIX line"         'printf "%s" "$out" | grep -q "replacing it" && ! printf "%s" "$out" | grep -q "FIX"'
    out=$("$PREP" --check --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" 2>&1); prc=$?
    echo "# drift" >> "$PD/inst.sh"
    out=$("$PREP" --check --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" 2>&1); prc=$?
    check "--check still reports an outdated copy as FIX" '[ $prc -eq 1 ] && printf "%s" "$out" | grep -q "FIX   installed copy" && grep -q "# drift" "$PD/inst.sh"'
    mkdir -p "$PD/ro"; chmod 555 "$PD/ro"
    out=$("$PREP" --dest "$PD/ro/inst.sh" --bin-dir "$BIN_DIR" 2>&1); prc=$?
    chmod 755 "$PD/ro"
    check "a failed install is FIX and exits 1"           '[ $prc -eq 1 ] && printf "%s" "$out" | grep -q "FIX   could not write"'
    check "the replaced copy is kept as .previous"        'grep -q "local edit" "$PD/inst.sh.previous"'
    out=$("$PREP" --dest "$PD/inst.sh" --bin-dir "$WORK/no-tools" 2>&1); prc=$?
    check "missing ffmpeg is reported and fails"          '[ $prc -eq 1 ] && printf "%s" "$out" | grep -q "FIX   .*ffmpeg is missing"'
    out=$("$PREP" --dest "$PD/inst.sh" --bin-dir "$BIN_DIR" --source "$MEDIA/does-not-exist.mov" 2>&1); prc=$?
    check "an unreadable source path fails the self-test" '[ $prc -eq 1 ] && printf "%s" "$out" | grep -q "source_readable=FAIL"'
    mkdir -p "$PD/lonely"; cp "$PREP" "$PD/lonely/"
    out=$("$PD/lonely/prepare-client.sh" --dest "$PD/x.sh" 2>&1); prc=$?
    check "no script beside it fails clearly"             '[ $prc -eq 1 ] && printf "%s" "$out" | grep -q "not found beside this file"'
    out=$("$PREP" --bogus 2>&1); prc=$?
    check "unknown option exits 2"                        '[ $prc -eq 2 ]'
fi

echo
echo "build-pkgs.sh"
BPK="$HERE/build-pkgs.sh"
if [ -x "$BPK" ] && command -v pkgbuild >/dev/null 2>&1; then
    PK="$WORK/pkgs"; VER=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$SCRIPT")
    out=$("$BPK" --output-dir "$PK" --tools-version 9.8.7 2>&1); prc=$?
    check "builds both packages"                          '[ $prc -eq 0 ] && [ -f "$PK/vid2mos-hardened-$VER.pkg" ] && [ -f "$PK/vid2mos-tools-9.8.7.pkg" ]'
    check "writes a sha256 beside each"                   '(cd "$PK" && shasum -a 256 -c vid2mos-hardened-$VER.sha256.txt vid2mos-tools-9.8.7.sha256.txt >/dev/null)'
    pkgutil --expand-full "$PK/vid2mos-hardened-$VER.pkg" "$PK/s" >/dev/null 2>&1
    pkgutil --expand-full "$PK/vid2mos-tools-9.8.7.pkg" "$PK/t" >/dev/null 2>&1
    check "script package: just the script, unchanged"   '[ "$(ls "$PK/s/Payload")" = "vid2mos-hardened.sh" ] && cmp -s "$SCRIPT" "$PK/s/Payload/vid2mos-hardened.sh"'
    check "script package: /Library/Scripts, script version" 'grep -q "install-location=\"/Library/Scripts\"" "$PK/s/PackageInfo" && grep -q "version=\"$VER\"" "$PK/s/PackageInfo"'
    check "files 755 root:wheel, install folder 755"      '! lsbom "$PK/s/Bom" "$PK/t/Bom" | grep -v "/\._" | awk -F"\t" "\$3 != \"0/0\" || (\$2 !~ /^(100755|40755)\$/)" | grep -q .'
    check "tools package: the tools and a script copy"   '[ "$(ls "$PK/t/Payload" | wc -l | tr -d " ")" = 9 ] && [ -f "$PK/t/Payload/batch-vid2mos.sh" ] && cmp -s "$SCRIPT" "$PK/t/Payload/vid2mos-hardened.sh" && [ ! -e "$PK/t/Payload/build-pkgs.sh" ]'
    check "tools package: installs in vid2mos-tools"     'grep -q "install-location=\"/Library/Scripts/vid2mos-tools\"" "$PK/t/PackageInfo"'
    out=$("$BPK" --output-dir "$PK/o" --only script --id-prefix com.example.vid2mos 2>&1); prc=$?
    check "--only script and --id-prefix"                 '[ $prc -eq 0 ] && [ "$(ls "$PK/o" | grep -c pkg$)" = 1 ] && printf "%s" "$out" | grep -q "identifier com.example.vid2mos,"'
    "$BPK" --only bogus >/dev/null 2>&1; r1=$?; "$BPK" --tools-version 1.x >/dev/null 2>&1; r2=$?
    "$BPK" --skip-notarize >/dev/null 2>&1; r3=$?
    check "bad options exit 2"                            '[ $r1 -eq 2 ] && [ $r2 -eq 2 ] && [ $r3 -eq 2 ]'
else
    echo "  (skipped: needs macOS pkgbuild)"
fi

echo
echo "Result: $pass passed, $fail failed"

# ------------------------------------------------------- original, for contrast
if [ -n "$ORIGINAL" ]; then
    echo
    echo "Original script, same media (informational):"
    export AWPST_SRV_HOME; AWPST_SRV_HOME="$(dirname "$BIN_DIR")"
    for f in normal.mp4 short3s.mp4 five-frames.mp4 nocount.ts still.jpg notes.mp4 does-not-exist.mp4; do
        o=$("$ORIGINAL" "$MEDIA/$f" 2>"$WORK/o_err.txt" < /dev/null); r=$?
        e=$(head -c 90 "$WORK/o_err.txt" | tr '\n' ' ')
        j="no"; [ -n "$o" ] && is_jpeg "$o" && j="yes"
        printf '  %-18s exit=%s  printed-path=%s  real-jpeg=%s  stderr="%s"\n' "$f" "$r" "$([ -n "$o" ] && echo yes || echo no)" "$j" "$e"
        [ -n "$o" ] && rm -f "$o"
    done
fi

[ $fail -eq 0 ]
