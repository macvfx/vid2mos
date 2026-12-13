#!/bin/bash
# vid2mos-hardened.sh - P5 Archive video preview generator (mosaic of 12 frames).
#
# Drop-in replacement for vid2mos.sh. Same contract with P5:
#   * argument  : full path of the video to convert  (or: -v <file> for a shell test)
#   * stdout    : ONLY the full path of the generated JPG, on success
#   * stderr    : nothing
#   * exit code : 0 on success, 1 on failure (and nothing on stdout)
#
# What is different from the original:
#   * Every run is logged (host, user, pid, input, result, seconds) to
#       $VID2MOS_LOG_DIR/vid2mos-YYYY-MM-DD.log (one file per day; folder defaults to /var/log
#       when writable, else /tmp; files older than VID2MOS_KEEP_DAYS, default 30, are pruned)  and to the system log via logger(1)
#     so a failed preview can be traced to the machine that ran it.
#   * ffmpeg runs with -nostdin and every tool gets stdin from /dev/null,
#     so nothing can sit waiting on an inherited pipe.
#   * ffprobe and ffmpeg each run under a watchdog, so an offline or very slow source cannot
#     hang the run. The watchdog never keeps stdout open. ffprobe gets VID2MOS_PROBE_TIMEOUT
#     (default 30 s). ffmpeg's limit grows with the file (1.3.0): 120 s plus 1 s per 50 MB,
#     at most 2 hours (1.4.3; was 1 s per 100 MB, at most 1 hour), because the mosaic decodes
#     the whole file: a 218 GB file took 9 minutes alone on a client and passed 38 minutes
#     inside a busy P5 batch. VID2MOS_TIMEOUT sets one fixed limit instead, as before 1.3.0;
#     VID2MOS_TIMEOUT=none (or 0) runs ffmpeg with no limit at all (1.4.3).
#   * A run that timed out is not tried a second time without the seek (1.3.0): that only
#     doubled the time spent on a file too big for the limit.
#   * Frame count "N/A", empty or 0 no longer breaks the arithmetic: the script falls
#     back to duration x frame rate, then to the first frames of the file.
#   * Clips shorter than the 10 s seek point (and still images) are retried without a seek.
#   * The output file name includes a short hash of the input path, so two files with
#     the same name in different folders cannot overwrite each other's preview.
#   * The result is checked: a missing or empty JPG is a failure, not a printed path.
#   * A symbolic link is not previewed (1.2.1): it fails at once with its own reason.
#   * A file inside a Synology @eaDir folder is not previewed (1.4.4): it fails at once with its own
#     reason. Those are the NAS's thumbnails, not footage; exclude @eaDir in the P5 plan as well.
#   * Optional second copy of the log in a shared folder (VID2MOS_SHARED_DIR), one file per
#     host per day, so a monitor can read every machine's runs from one place. The copy is
#     best effort: it is written in the background and can never delay or fail a run.
#   * A codec Archiware's ffmpeg cannot decode (1.4.0; e.g. PNG video from After Effects, which
#     P5's bundled ffmpeg 7.1 is built without) is tried once more with a second ffmpeg, by default
#     /usr/local/bin/ffmpeg + ffprobe when both are there. The log names the codec and which
#     ffmpeg made the preview. Only "no decoder" triggers it: any other failure stays a failure.
#   * Files that cannot have a preview are named, not retried (1.4.1): an empty file fails at once,
#     a file ffmpeg cannot open is not tried a second time, and a sound-only movie or MXF says so.
#   * A video track whose tag ffmpeg does not know (1.4.2) is decoded with a named decoder when the
#     tag is known to be a format ffmpeg can read: Canon XF-AVC Intra rewrapped in MOV is tagged
#     "xfia", which every ffmpeg so far reports as codec "none", yet it is plain H.264. Add more
#     with VID2MOS_FORCE_DECODERS. An unknown tag is named in the log instead of "none".
#   * --version and --selftest [source-path] for pre-flight checks (see below).
#   * --test (or VID2MOS_MODE=test) for test runs that stay out of P5's log (see below).
#
# Test mode (--test before the file, or VID2MOS_MODE=test). Same preview, same stdout contract,
# but nothing reaches the log P5's runs use or the monitor reads:
#   * log goes to $VID2MOS_LOG, else <output folder>/vid2mos-test-YYYY-MM-DD.log; never the
#     daily log folder, never the shared folder (VID2MOS_SHARED_DIR is ignored), never syslog
#   * output folder defaults to /tmp/vid2mos-test-<user> instead of /tmp
#   * every log line carries mode=test (before pid=), so a reader that expects
#     "user=U pid=N" never takes it for a P5 run
#
# Modes besides a normal run (neither is used by P5; both write to stdout):
#   --version              print the script version
#   --selftest [path]      check this machine: ffmpeg/ffprobe, temp and log folders, the shared
#                          folder (when set) and, if a path is given, that it is readable.
#                          Prints key=value lines and ends with result=PASS or result=FAIL.
#                          Exit 0 on PASS. Writes no START line and no preview.
#
# Environment (all optional):
#   VID2MOS_BIN_DIR        folder holding ffmpeg + ffprobe (tests / non-standard installs)
#   VID2MOS_FFMPEG         ffmpeg to use, overriding the folder above (absolute path)
#   VID2MOS_FFPROBE        ffprobe to use, overriding the folder above (absolute path)
#   VID2MOS_MODE           "test" = test mode, as --test
#   VID2MOS_FOLLOW_SYMLINKS  1 = preview what a symbolic link points to (default: a link is
#                          logged as FAIL "source is a symbolic link, not previewed", exit 1)
#   AWPST_SRV_HOME         set by P5; ffmpeg/ffprobe are taken from $AWPST_SRV_HOME/bin
#   VID2MOS_TMP            output folder (default /tmp)
#   VID2MOS_LOG_DIR        folder for the daily logs (default /var/log if writable, else /tmp)
#   VID2MOS_KEEP_DAYS      days of daily logs to keep (default 30)
#   VID2MOS_LOG_MAX_BYTES  size at which a log file moves to .1, .2, ... (default 20 MB)
#   VID2MOS_LOG            pin ONE fixed log file instead of daily files (tests)
#   VID2MOS_SHARED_DIR     also copy every log line to $VID2MOS_SHARED_DIR/vid2mos-<host>-YYYY-MM-DD.log
#   VID2MOS_FORCE_DECODERS more "tag=decoder" pairs, space-separated, for video tracks ffmpeg
#                          reports as codec "none" (built in: xfia=h264)
#   VID2MOS_TIMEOUT        one fixed ffmpeg limit in seconds, whatever the file size;
#                          none or 0 = no limit (1.4.3; 0 used to time out at once)
#   VID2MOS_TIMEOUT_BASE   scaled limit: seconds for any file (default 120)
#   VID2MOS_TIMEOUT_RATE   scaled limit: MB of file per extra second (default 50)
#   VID2MOS_TIMEOUT_MAX    scaled limit: ceiling in seconds (default 7200)
#   VID2MOS_PROBE_TIMEOUT  ffprobe limit, seconds
#   VID2MOS_FALLBACK_BIN_DIR  folder of the second ffmpeg + ffprobe, used only when the first has
#                          no decoder for the file (default /usr/local/bin; set it empty to turn
#                          the fallback off)

VERSION="1.4.4"
MODE=""
VERBOSE=""
TEST_MODE=""
[ "$VID2MOS_MODE" = "test" ] && TEST_MODE=1
# Leading options, in any order. P5 always passes one absolute path, which never starts with "-".
while [ $# -gt 0 ]; do
    case "$1" in
        --version)  MODE=version; shift;;
        --selftest) MODE=selftest; shift;;
        --test)     TEST_MODE=1; shift;;
        -v)         VERBOSE=1; shift;;
        *)          break;;
    esac
done
input_file="$1"

# ---------------------------------------------------------------- settings
if [ -n "$VID2MOS_BIN_DIR" ]; then
    AW_BIN="$VID2MOS_BIN_DIR"
elif [ -n "$AWPST_SRV_HOME" ]; then
    AW_BIN="$AWPST_SRV_HOME/bin"
else
    AW_BIN="/usr/local/aw/bin"
fi
FFMPEG="${VID2MOS_FFMPEG:-$AW_BIN/ffmpeg}"
FFPROBE="${VID2MOS_FFPROBE:-$AW_BIN/ffprobe}"
if [ -n "$TEST_MODE" ]; then
    TMP="${VID2MOS_TMP:-/tmp/vid2mos-test-$(id -un)}"
    [ -d "$TMP" ] || mkdir -p "$TMP" 2>/dev/null
else
    TMP="${VID2MOS_TMP:-/tmp}"
fi
# Log file. One file per day (vid2mos-YYYY-MM-DD.log): no renaming, so concurrent runs cannot
# race, and old days stay put until VID2MOS_KEEP_DAYS (default 30) have passed.
# VID2MOS_LOG pins one fixed file instead (used by the tests).
LOG_KEEP_DAYS="${VID2MOS_KEEP_DAYS:-30}"
LOG_MAX_BYTES="${VID2MOS_LOG_MAX_BYTES:-20971520}"   # 20 MB per file before it rotates
LOG_DIR=""
if [ -n "$VID2MOS_LOG" ]; then
    LOG="$VID2MOS_LOG"
elif [ -n "$TEST_MODE" ]; then
    LOG="$TMP/vid2mos-test-$(date +%Y-%m-%d).log"   # never the daily log folder
else
    LOG_DIR="${VID2MOS_LOG_DIR:-}"
    if [ -z "$LOG_DIR" ]; then
        if [ -w /var/log ]; then LOG_DIR=/var/log; else LOG_DIR=/tmp; fi   # P5 runs as root
    fi
    LOG="$LOG_DIR/vid2mos-$(date +%Y-%m-%d).log"
fi
SHARED_DIR="${VID2MOS_SHARED_DIR:-}"
[ -n "$TEST_MODE" ] && SHARED_DIR=""
MODE_TAG=""
[ -n "$TEST_MODE" ] && MODE_TAG="mode=test "
# ffmpeg limit: fixed when VID2MOS_TIMEOUT is set, else scaled to the file size once it is known.
TIMEOUT_BASE="${VID2MOS_TIMEOUT_BASE:-120}"
TIMEOUT_RATE="${VID2MOS_TIMEOUT_RATE:-50}"
TIMEOUT_MAX="${VID2MOS_TIMEOUT_MAX:-7200}"
case "$TIMEOUT_BASE" in ''|*[!0-9]*) TIMEOUT_BASE=120;; esac
case "$TIMEOUT_RATE" in ''|*[!0-9]*|0) TIMEOUT_RATE=50;; esac
case "$TIMEOUT_MAX"  in ''|*[!0-9]*|0) TIMEOUT_MAX=7200;; esac
FFMPEG_TIMEOUT="$VID2MOS_TIMEOUT"
case "$FFMPEG_TIMEOUT" in
    none|NONE|None) FFMPEG_TIMEOUT=none;;               # no limit (1.4.3)
    *[!0-9]*) FFMPEG_TIMEOUT=120;;
    '') ;;                                              # unset stays empty: scaled
    *) [ "$FFMPEG_TIMEOUT" -ge 1 ] 2>/dev/null || FFMPEG_TIMEOUT=none;;   # 0: no limit, not "at once"
esac
PROBE_TIMEOUT="${VID2MOS_PROBE_TIMEOUT:-30}"
# Second ffmpeg, for codecs the first was built without. "-" not ":-": set but empty = off.
FALLBACK_BIN="${VID2MOS_FALLBACK_BIN_DIR-/usr/local/bin}"

position=10                    # seek point, seconds
tiles_x=4; tiles_y=3           # 4 x 3 = 12 frames
frames_wanted=$(( tiles_x * tiles_y ))
tiling="${tiles_x}x${tiles_y}"

HOST=$(hostname -s 2>/dev/null || echo unknown)
START=$SECONDS

# ----------------------------------------------------------------- logging
# Second copy of a line in the shared folder. A share can be stale or unmounted, and a write to
# one can block for a long time, so the write runs in a detached background job that nothing
# waits for, with its output closed. At worst a few stuck writers pile up; the run itself is
# never delayed and never fails because of the share. Lines from one run can land out of order
# by a moment, so readers must pair START with OK/FAIL by host and pid, never by position.
shared_copy() {
    [ -n "$SHARED_DIR" ] || return 0
    local f="$SHARED_DIR/vid2mos-$HOST-$(date +%Y-%m-%d).log"
    ( printf '%s\n' "$1" >> "$f" ) > /dev/null 2>&1 < /dev/null &
    return 0
}

# Never writes to stdout or stderr (P5 forbids it); -v echoes to stderr for shell tests.
log() {
    local line
    line="$(date '+%Y-%m-%d %H:%M:%S %z') host=$HOST user=$(id -un) ${MODE_TAG}pid=$$ $*"
    if [ -n "$LOG_DIR" ] && [ ! -e "$LOG" ]; then   # first line of a new day: prune old days
        find "$LOG_DIR" -maxdepth 1 -name 'vid2mos-*.log*' -mtime +"$LOG_KEEP_DAYS" -delete 2>/dev/null
    fi
    # Size rotation: the full file moves to the next free .1, .2, ... and is never overwritten
    # (up to 1.1.0 it went to .1 with -f at 5 MB, so a second rotation on a busy day lost the
    # first one's lines). mv -n never replaces; two runs racing here just leave one rotation.
    if [ -f "$LOG" ] && [ "$(stat -f %z "$LOG" 2>/dev/null || echo 0)" -gt "$LOG_MAX_BYTES" ]; then
        local n=1
        while [ -e "$LOG.$n" ]; do n=$(( n + 1 )); done
        mv -n "$LOG" "$LOG.$n" 2>/dev/null
    fi
    printf '%s\n' "$line" >> "$LOG" 2>/dev/null
    shared_copy "$line"
    [ -n "$TEST_MODE" ] || logger -t vid2mos "host=$HOST pid=$$ $*" >/dev/null 2>&1
    [ -n "$VERBOSE" ] && printf '%s\n' "$line" >&2
    return 0
}

fail() {
    log "FAIL ($(( SECONDS - START ))s) $1 input=\"$input_file\""
    exit 1
}

# ------------------------------------------------------------- other modes
if [ "$MODE" = "version" ]; then
    echo "vid2mos-hardened $VERSION"
    exit 0
fi

if [ "$MODE" = "selftest" ]; then
    st_ok=1
    st_check() {   # st_check <label> <test-command...> : prints label=ok or label=FAIL
        local label=$1; shift
        if "$@" 2>/dev/null; then echo "$label=ok"; else echo "$label=FAIL"; st_ok=0; fi
    }
    echo "version=$VERSION"
    echo "host=$HOST"
    echo "user=$(id -un)"
    echo "script=$0"
    echo "mode=$([ -n "$TEST_MODE" ] && echo test || echo normal)"
    echo "bin_dir=$AW_BIN"
    if [ "$FFMPEG_TIMEOUT" = none ]; then echo "ffmpeg_timeout=none"
    elif [ -n "$FFMPEG_TIMEOUT" ]; then echo "ffmpeg_timeout=fixed ${FFMPEG_TIMEOUT}s"
    else echo "ffmpeg_timeout=scaled ${TIMEOUT_BASE}s + 1s per ${TIMEOUT_RATE} MB, max ${TIMEOUT_MAX}s"; fi
    echo "ffmpeg_path=$FFMPEG"
    echo "ffprobe_path=$FFPROBE"
    st_check ffmpeg  test -x "$FFMPEG"
    st_check ffprobe test -x "$FFPROBE"
    # First line of -version, e.g. "ffmpeg version 7.1 Copyright ...": tells clients apart.
    [ -x "$FFMPEG" ]  && echo "ffmpeg_version=$("$FFMPEG" -version 2>/dev/null < /dev/null | head -n 1)"
    [ -x "$FFPROBE" ] && echo "ffprobe_version=$("$FFPROBE" -version 2>/dev/null < /dev/null | head -n 1)"
    # The fallback is optional: reported, never a FAIL.
    if [ -z "$FALLBACK_BIN" ]; then
        echo "fallback_ffmpeg=off"
    elif [ "$FALLBACK_BIN" = "$AW_BIN" ]; then
        echo "fallback_ffmpeg=same folder as bin_dir (no fallback)"
    elif [ -x "$FALLBACK_BIN/ffmpeg" ] && [ -x "$FALLBACK_BIN/ffprobe" ]; then
        echo "fallback_ffmpeg=$FALLBACK_BIN/ffmpeg"
        echo "fallback_ffmpeg_version=$("$FALLBACK_BIN/ffmpeg" -version 2>/dev/null < /dev/null | head -n 1)"
    else
        echo "fallback_ffmpeg=none ($FALLBACK_BIN/ffmpeg and ffprobe not both there)"
    fi
    st_check tmp_dir test -d "$TMP" -a -w "$TMP"
    if [ -n "$LOG_DIR" ]; then
        echo "log_dir=$LOG_DIR"
        st_check log_dir_writable test -w "$LOG_DIR"
    else
        echo "log_file=$LOG"
    fi
    if [ -n "$SHARED_DIR" ]; then
        echo "shared_dir=$SHARED_DIR"
        # A stale mount can hang a test, so probe in the background and give it 5 s.
        probe_mark="$TMP/.vid2mos-selftest.$$"
        ( : > "$SHARED_DIR/.vid2mos-selftest-$HOST-$$" && rm -f "$SHARED_DIR/.vid2mos-selftest-$HOST-$$" && : > "$probe_mark" ) \
            > /dev/null 2>&1 < /dev/null &
        st_wait=0
        while [ ! -e "$probe_mark" ] && [ "$st_wait" -lt 5 ]; do sleep 1; st_wait=$(( st_wait + 1 )); done
        if [ -e "$probe_mark" ]; then echo "shared_dir_writable=ok"; rm -f "$probe_mark"
        else echo "shared_dir_writable=FAIL"; st_ok=0; fi
    else
        echo "shared_dir=unset"
    fi
    if [ -n "$input_file" ]; then
        echo "source=$input_file"
        st_check source_readable test -r "$input_file"
    fi
    if [ "$st_ok" = 1 ]; then echo "result=PASS"; exit 0; fi
    echo "result=FAIL"; exit 1
fi

log "START input=\"$input_file\" script=$0 bin=$AW_BIN ffmpeg=\"$FFMPEG\" ffprobe=\"$FFPROBE\""

# ---------------------------------------------------------------- watchdog
# run_limited <seconds> <command...>   stdin from /dev/null; kills the command on timeout.
# The watchdog's output is sent to /dev/null so it never holds P5's pipes open.
# When the command has already finished, the watchdog exits without touching the marker.
# A limit of "none" runs the command with no watchdog (VID2MOS_TIMEOUT=none, 1.4.3).
run_limited() {
    local limit=$1; shift
    if [ "$limit" = none ]; then
        "$@" < /dev/null &
        local np=$!
        wait "$np" 2>/dev/null
        return $?
    fi
    "$@" < /dev/null &
    local pid=$!
    ( sleep "$limit"; kill -0 "$pid" 2>/dev/null || exit 0; : > "$TIMEOUT_MARK"; kill -TERM "$pid" 2>/dev/null; sleep 2; kill -KILL "$pid" 2>/dev/null ) \
        > /dev/null 2>&1 < /dev/null &
    local watchdog=$!
    wait "$pid" 2>/dev/null
    local rc=$?
    pkill -P "$watchdog" 2>/dev/null
    kill "$watchdog" 2>/dev/null
    wait "$watchdog" 2>/dev/null
    return "$rc"
}

is_posint() { case "$1" in ''|*[!0-9]*) return 1;; *) [ "$1" -ge 1 ];; esac; }

# ------------------------------------------------------------------- checks
[ -n "$input_file" ]     || fail "no input file given"
# A symbolic link is archived by P5 as a link, not as the media it points to, so a preview of the
# target would not belong to the entry; links inside Final Cut Pro libraries (Original Media) are
# the common case and make ffmpeg fail. Checked before -f so a broken link reads the same way.
if [ -L "$input_file" ] && [ "${VID2MOS_FOLLOW_SYMLINKS:-}" != 1 ]; then
    fail "source is a symbolic link, not previewed"
fi
# A Synology NAS keeps thumbnails in @eaDir folders under the media's own names and extensions (1.4.4):
# they are not the footage, and a preview of one would only be a picture of a thumbnail.
case "$input_file" in */@eaDir/*) fail "source is in a Synology @eaDir folder, not previewed";; esac
[ -f "$input_file" ]     || fail "input file not found or not readable"
# An empty file has no picture however often it is tried (1.4.1). Said before ffmpeg is started.
[ -s "$input_file" ]     || fail "source is empty (0 bytes), not previewed"
[ -x "$FFMPEG" ]         || fail "ffmpeg not executable at $FFMPEG"
[ -x "$FFPROBE" ]        || fail "ffprobe not executable at $FFPROBE"
[ -d "$TMP" ] && [ -w "$TMP" ] || fail "output folder $TMP not writable"

# ------------------------------------------------------- ffmpeg time limit
file_size() {   # bytes, or empty. GNU stat takes -c, BSD (macOS) stat takes -f.
    if stat -c %s /dev/null > /dev/null 2>&1; then stat -L -c %s -- "$1"; else stat -L -f %z -- "$1"; fi 2> /dev/null
}
size_bytes=$(file_size "$input_file")
case "$size_bytes" in ''|*[!0-9]*) size_bytes=0;; esac
size_text=$(awk -v b="$size_bytes" 'BEGIN { printf "%.1f GB", b / 1e9 }')
if [ "$FFMPEG_TIMEOUT" = none ]; then
    limit_text="no limit"
elif [ -n "$FFMPEG_TIMEOUT" ]; then
    limit_text="fixed limit"
else
    FFMPEG_TIMEOUT=$(( TIMEOUT_BASE + size_bytes / (TIMEOUT_RATE * 1000000) ))
    [ "$FFMPEG_TIMEOUT" -le "$TIMEOUT_MAX" ] || FFMPEG_TIMEOUT=$TIMEOUT_MAX
    [ "$FFMPEG_TIMEOUT" -ge 1 ] || FFMPEG_TIMEOUT=1
    limit_text="limit for $size_text"
fi

# ------------------------------------------------------ probe: frame count
probe_file="$TMP/.vid2mos-probe.$$"
TIMEOUT_MARK="$TMP/.vid2mos-timeout.$$"   # created by the watchdog only when it fires
trap 'rm -f "$probe_file" "$probe_file".* "$TIMEOUT_MARK"' EXIT

probe() {   # probe <entries>  -> first value on one line, or empty
    # ffprobe runs directly under the watchdog (no wrapper shell), so a timeout kills ffprobe itself.
    run_limited "$PROBE_TIMEOUT" "$FFPROBE" -v error -select_streams v:0 \
        -show_entries "$1" -of default=noprint_wrappers=1:nokey=1 "$input_file" \
        > "$probe_file" 2> /dev/null
    head -n 1 "$probe_file" 2>/dev/null | tr -d '"[:space:]'
}

probe_audio() {   # "audio" when the file has a sound track, else empty
    run_limited "$PROBE_TIMEOUT" "$FFPROBE" -v error -select_streams a:0 \
        -show_entries stream=codec_type -of default=noprint_wrappers=1:nokey=1 "$input_file" \
        > "$probe_file" 2> /dev/null
    head -n 1 "$probe_file" 2>/dev/null | tr -d '"[:space:]'
}

total_frames=$(probe stream=nb_frames)
method="nb_frames"
if ! is_posint "$total_frames"; then
    # No usable frame count (common for MXF, TS, some MKV): estimate from duration x rate.
    duration=$(probe format=duration)
    rate=$(probe stream=avg_frame_rate)
    total_frames=$(awk -v d="$duration" -v r="$rate" 'BEGIN {
        split(r, f, "/"); fps = (f[2] > 0) ? f[1] / f[2] : f[1] + 0
        if (d + 0 > 0 && fps > 0) printf "%d", d * fps; else print 0 }' 2>/dev/null)
    method="duration*rate"
fi

if is_posint "$total_frames"; then
    interval=$(( total_frames / frames_wanted ))
    [ "$interval" -ge 1 ] || interval=1
else
    interval=1                    # unknown length: just take the first frames
    method="unknown"
fi

# ----------------------------------------------------------- make the mosaic
base=$(basename -- "$input_file")
base="${base%.*}"
hash=$(printf '%s' "$input_file" | shasum 2>/dev/null | cut -c1-8)
output_file="$TMP/${base}-${hash}.jpg"
ffmpeg_log="$TMP/${base}-${hash}.log"
rm -f "$output_file"

DECODER=()       # (-c:v NAME) when the track's tag is not one ffmpeg knows (1.4.2)

make_mosaic() {   # make_mosaic [seek-seconds]   (no argument = no -ss at all)
    local seek=()
    [ -n "$1" ] && seek=(-ss "$1")
    rm -f "$output_file" "$TIMEOUT_MARK"   # a probe timeout must not be blamed on ffmpeg
    run_limited "$FFMPEG_TIMEOUT" "$FFMPEG" \
        -nostdin -hide_banner -loglevel error \
        "${seek[@]}" ${DECODER[@]+"${DECODER[@]}"} -i "$input_file" \
        -an -sn -dn \
        -frames 1 \
        -filter:v "select=not(mod(n\,$interval)),scale=320:240,tile=$tiling" \
        -y "$output_file" > /dev/null 2> "$ffmpeg_log"
    return $?
}

# ffmpeg could not open the file at all (no movie header, not a movie): the seek is not to blame.
# Invalid data met later, while decoding, also gives rc=183 and is still tried without the seek.
cannot_open() { grep -q "Error opening input" "$ffmpeg_log" 2>/dev/null; }

try_mosaic() {   # the seek pass, then (unless it timed out) one pass without the seek; sets rc
    make_mosaic "$position"; rc=$?
    if [ ! -s "$output_file" ] && [ ! -e "$TIMEOUT_MARK" ] && ! cannot_open; then
        # Short clip (shorter than the seek point), a still image, or the seek found nothing:
        # retry with no seek at all (note: "-ss 0" makes ffmpeg 7.x emit nothing for a JPEG).
        # Not after a timeout: a second pass over the whole file would only take longer.
        log "retry without seek rc=$rc input=\"$input_file\""
        make_mosaic; rc=$?
    fi
}

# The codec ffmpeg says it has no decoder for, or empty. ffmpeg 7+: "Decoding requested, but no
# decoder found for: png"; older: "Decoder (codec png) not found for input stream #0:0".
missing_decoder() {
    sed -n -e 's/.*no decoder found for: *\([A-Za-z0-9_]*\).*/\1/p' \
           -e 's/.*Decoder (codec \([A-Za-z0-9_]*\)) not found.*/\1/p' "$ffmpeg_log" 2>/dev/null | head -n 1
}

# The video track's tag ("xfia", "avc1"), as ffprobe reads it, or empty.
track_tag() { probe stream=codec_tag_string | tr -cd 'A-Za-z0-9_.-'; }

# The decoder to force for a tag ffmpeg reports as codec "none", or empty. Built-in pairs are
# only those seen on real files; a site adds its own with VID2MOS_FORCE_DECODERS="tag=decoder".
forced_decoder() {
    local pair
    for pair in xfia=h264 $VID2MOS_FORCE_DECODERS; do
        case "$pair" in "$1"=*) printf '%s' "${pair#*=}" | tr -cd 'A-Za-z0-9_'; return 0;; esac
    done
    return 0
}

try_mosaic
fallback_note=""
no_decoder=""
tag=""
if [ ! -s "$output_file" ] && [ ! -e "$TIMEOUT_MARK" ]; then
    no_decoder=$(missing_decoder)
fi
# Codec "none": ffmpeg did not recognise the track's tag at all (1.4.2). When the tag is a known
# alias of a format ffmpeg reads, the same ffmpeg is run again with that decoder named.
if [ "$no_decoder" = "none" ]; then
    tag=$(track_tag)
    forced=$(forced_decoder "$tag")
    if [ -n "$tag" ] && [ -n "$forced" ]; then
        log "track tag $tag not recognised by $FFMPEG: decoding it as $forced input=\"$input_file\""
        DECODER=(-c:v "$forced")
        try_mosaic
        if [ -s "$output_file" ]; then
            no_decoder=""
            fallback_note=" decoder=$forced tag=$tag"
        elif [ ! -e "$TIMEOUT_MARK" ]; then
            fail "ffmpeg failed (rc=$rc) decoding track tag $tag as $forced see $ffmpeg_log"
        else
            no_decoder=""
        fi
    fi
fi
# How the missing codec is named in a failure: "none" says nothing, the tag does.
decoder_text="$no_decoder"
[ "$no_decoder" = "none" ] && decoder_text="none (video track tag ${tag:-unknown} not recognised)"
if [ -n "$no_decoder" ]; then
    if [ -n "$FALLBACK_BIN" ] && [ "$FALLBACK_BIN" != "$AW_BIN" ] && [ "$FALLBACK_BIN/ffmpeg" != "$FFMPEG" ] \
       && [ -x "$FALLBACK_BIN/ffmpeg" ] && [ -x "$FALLBACK_BIN/ffprobe" ]; then
        log "no decoder for $decoder_text in $FFMPEG: trying $FALLBACK_BIN/ffmpeg input=\"$input_file\""
        first_ffmpeg="$FFMPEG"
        FFMPEG="$FALLBACK_BIN/ffmpeg"; FFPROBE="$FALLBACK_BIN/ffprobe"
        try_mosaic
        if [ -s "$output_file" ]; then
            fallback_note=" fallback=\"$FFMPEG\" codec=$no_decoder"
        elif [ ! -e "$TIMEOUT_MARK" ]; then
            fail "ffmpeg failed (rc=$rc) with the fallback $FFMPEG, after no decoder for $decoder_text in $first_ffmpeg see $ffmpeg_log"
        fi
    elif [ -z "$FALLBACK_BIN" ]; then
        fail "ffmpeg has no decoder for $decoder_text (rc=$rc), fallback off see $ffmpeg_log"
    elif [ "$FALLBACK_BIN" = "$AW_BIN" ]; then
        fail "ffmpeg has no decoder for $decoder_text (rc=$rc), the fallback folder is P5's own see $ffmpeg_log"
    elif [ "$FALLBACK_BIN/ffmpeg" = "$FFMPEG" ]; then
        # 1.4.2: this used to read "no fallback ffmpeg in /usr/local/bin" although it is there.
        fail "ffmpeg has no decoder for $decoder_text (rc=$rc) in $FFMPEG, which is already the fallback see $ffmpeg_log"
    else
        fail "ffmpeg has no decoder for $decoder_text (rc=$rc), no usable ffmpeg and ffprobe in $FALLBACK_BIN for $(id -un 2>/dev/null) see $ffmpeg_log"
    fi
fi

# A readable file with sound and no picture (OP-Atom MXF tracks, sound saved as a movie). Asked only
# after a failure, so a normal run costs nothing more.
if [ ! -s "$output_file" ] && [ ! -e "$TIMEOUT_MARK" ] && ! cannot_open; then
    if [ -z "$(probe stream=codec_type)" ] && [ -n "$(probe_audio)" ]; then
        rm -f "$ffmpeg_log"
        fail "no video stream (sound only), not previewed"
    fi
fi

if [ $rc -ne 0 ] && [ ! -s "$output_file" ]; then
    if [ -e "$TIMEOUT_MARK" ]; then
        fail "ffmpeg TIMED OUT after ${FFMPEG_TIMEOUT}s and was killed ($limit_text, rc=$rc) see $ffmpeg_log"
    fi
    fail "ffmpeg failed (rc=$rc) see $ffmpeg_log"
fi
[ -s "$output_file" ] || fail "no preview produced (rc=$rc) see $ffmpeg_log"

# Success: the log of a clean run is not needed.
rm -f "$ffmpeg_log"
log "OK ($(( SECONDS - START ))s) frames=$total_frames via=$method interval=$interval limit=${FFMPEG_TIMEOUT}$([ "$FFMPEG_TIMEOUT" = none ] || echo s)${fallback_note} input=\"$input_file\" output=\"$output_file\""
printf '%s\n' "$output_file"
exit 0
