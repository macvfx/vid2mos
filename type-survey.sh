#!/bin/bash
# type-survey.sh - survey ALL file extensions under a folder (not just size-survey.sh's fixed list),
# summarise counts, sizes, read-time estimates, and optionally sample-probe candidate extensions
# against both P5's ffmpeg and a custom compiled ffmpeg to decide what else to point vid2mos at.
#
# Usage:
#   ./type-survey.sh <folder> [--report FILE] [--rate MBPS] [--timeout S]
#                    [--probe] [--samples N] [--min-mb N]
#                    [--p5-bin DIR] [--custom-bin DIR] [--all]
#
#   <folder>      folder searched recursively (read-only; nothing is opened except with --probe)
#   --report      tab-separated per-extension summary (default: /tmp/vid2mos-types-<time>.tsv)
#   --rate        read speed in MB/s for read-time estimate (default 400, same as size-survey.sh)
#   --timeout     preview timeout in seconds to compare against (default 120)
#   --probe       sample up to --samples files per candidate extension with ffprobe + 1-frame ffmpeg
#                 decode using both --p5-bin and --custom-bin (30 s watchdog per call)
#   --samples     max files to test per extension when --probe is set (default 3)
#   --min-mb      minimum total size in MB for "unknown" extensions to be probed (default 10)
#   --p5-bin      folder with P5's ffmpeg + ffprobe (default: $AWPST_SRV_HOME/bin or /usr/local/aw/bin)
#   --custom-bin  folder with your custom compiled ffmpeg + ffprobe (default: /usr/local/bin)
#   --all         also show tiny/non-media extensions in the terminal table (report always has all)
#
# Symbolic links are counted, not followed (vid2mos-hardened.sh 1.2.1+ skips them). ._* files are skipped.

DIR=""; REPORT="/tmp/vid2mos-types-$(date +%Y%m%d-%H%M%S).tsv"
RATE=400; TIMEOUT=120; PROBE=""; SAMPLES=3; MIN_MB=10; SHOW_ALL=""
P5_BIN="${AWPST_SRV_HOME:-/usr/local/aw}/bin"
CUSTOM_BIN="${VID2MOS_FALLBACK_BIN_DIR:-/usr/local/bin}"

while [ $# -gt 0 ]; do
    case "$1" in
        --report|--rate|--timeout|--samples|--min-mb|--p5-bin|--custom-bin)
            [ $# -ge 2 ] || { echo "$1 needs a value" >&2; exit 2; };;
    esac
    case "$1" in
        --report)     REPORT="$2"; shift 2;;
        --rate)       RATE="$2"; shift 2;;
        --timeout)    TIMEOUT="$2"; shift 2;;
        --probe)      PROBE=1; shift;;
        --samples)    SAMPLES="$2"; shift 2;;
        --min-mb)     MIN_MB="$2"; shift 2;;
        --p5-bin)     P5_BIN="$2"; shift 2;;
        --custom-bin) CUSTOM_BIN="$2"; shift 2;;
        --all)        SHOW_ALL=1; shift;;
        -h|--help)    sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
        -*)           echo "unknown option: $1" >&2; exit 2;;
        *)            DIR="$1"; shift;;
    esac
done

[ -d "$DIR" ] || { echo "usage: $0 <folder> [--probe] [--p5-bin DIR] [--custom-bin DIR]" >&2; exit 2; }
for n_arg in "$RATE" "$TIMEOUT" "$SAMPLES" "$MIN_MB"; do
    case "$n_arg" in ''|*[!0-9]*) echo "numeric option expected, got: $n_arg" >&2; exit 2;; esac
done
[ "$SAMPLES" -ge 1 ] || { echo "--samples must be >= 1" >&2; exit 2; }

# Found out now, not after a long survey. An existing report is left alone; a new empty one is
# removed again, so a report written inside <folder> is not counted as one of its files.
had_report=""; [ -e "$REPORT" ] && had_report=1
{ : >> "$REPORT"; } 2>/dev/null || { echo "cannot write the report: $REPORT" >&2; exit 2; }
[ -n "$had_report" ] || rm -f "$REPORT"

if [ -n "$PROBE" ]; then
    HAVE_P5=0; HAVE_CUSTOM=0
    [ -x "$P5_BIN/ffmpeg" ] && [ -x "$P5_BIN/ffprobe" ] && HAVE_P5=1
    [ -x "$CUSTOM_BIN/ffmpeg" ] && [ -x "$CUSTOM_BIN/ffprobe" ] && HAVE_CUSTOM=1
    if [ "$HAVE_P5" -eq 0 ] && [ "$HAVE_CUSTOM" -eq 0 ]; then
        echo "neither --p5-bin ($P5_BIN) nor --custom-bin ($CUSTOM_BIN) has executable ffmpeg+ffprobe" >&2
        exit 2
    fi
fi

if stat -f '%z' /dev/null >/dev/null 2>&1; then STAT_MODE="bsd"; else STAT_MODE="gnu"; fi

TMP_DIR=$(mktemp -d /tmp/vid2mos-types.XXXXXX) || exit 2
trap 'rm -rf "$TMP_DIR"' EXIT
RAW_TSV="$TMP_DIR/raw.tsv"
SAMPLES_TSV="$TMP_DIR/samples.tsv"
SUMMARY_TSV="$TMP_DIR/summary.tsv"
: > "$SAMPLES_TSV"   # stays empty when every file is 0 bytes

# -H: <folder> itself may be a symbolic link; links inside it are still not followed.
if [ "$STAT_MODE" = "bsd" ]; then
    find -H "$DIR" \( -name '.Trashes' -o -name '.Spotlight-V100' -o -name '.fseventsd' \
        -o -name '@eaDir' -o -name '#recycle' -o -name '.TemporaryItems' \) -prune \
        -o -type f ! -name '._*' ! -name '.DS_Store' -exec stat -f $'%z\t%N' {} + 2>/dev/null > "$RAW_TSV"
else
    find -H "$DIR" \( -name '.Trashes' -o -name '.Spotlight-V100' -o -name '.fseventsd' \
        -o -name '@eaDir' -o -name '#recycle' -o -name '.TemporaryItems' \) -prune \
        -o -type f ! -name '._*' ! -name '.DS_Store' -exec stat -c $'%s\t%n' {} + 2>/dev/null > "$RAW_TSV"
fi
links=$(find -H "$DIR" -type l ! -name '._*' 2>/dev/null | wc -l | tr -d ' ')

echo "Folder     : $DIR"
echo "Report     : $REPORT"
echo "Estimate   : read at $RATE MB/s, compared with a ${TIMEOUT}s timeout"
if [ -n "$PROBE" ]; then
    echo "P5 bin     : $P5_BIN ($([ "$HAVE_P5" -eq 1 ] && echo ready || echo missing))"
    echo "Custom bin : $CUSTOM_BIN ($([ "$HAVE_CUSTOM" -eq 1 ] && echo ready || echo missing))"
fi
echo

awk -F'\t' -v rate="$RATE" -v timeout="$TIMEOUT" -v samples="$SAMPLES" \
    -v samples_out="$SAMPLES_TSV" -v summary_out="$SUMMARY_TSV" '
function human(b) {
    if (b >= 1e12) return sprintf("%.2f TB", b / 1e12)
    if (b >= 1e9)  return sprintf("%.1f GB", b / 1e9)
    if (b >= 1e6)  return sprintf("%.0f MB", b / 1e6)
    return sprintf("%.0f KB", b / 1e3)
}
function classify(ext) {
    if (ext ~ /^(mov|mp4)$/)
        return "typical"
    if (ext ~ /^(m4v|mxf|mkv|avi|mts|m2ts|ts|mpg|mpeg|wmv|webm)$/)
        return "in-survey"
    if (ext ~ /^(r3d|braw)$/)
        return "survey-prop-raw"
    if (ext ~ /^(jpg|jpeg|png|tif|tiff)$/)
        return "still-or-seq"
    if (ext ~ /^(m2v|vob|dv|dif|flv|f4v|asf|3gp|3g2|ogv|crm|cine|insv|lrv|360|y4m|ivf|gxf|lxf|wtv|nut|tod|mod|vro|m2t)$/)
        return "video-candidate"
    if (ext ~ /^(ari|arx)$/)
        return "prop-raw"
    if (ext ~ /^(exr|dpx|dng|cin|tga|psd|psb|cr2|cr3|nef|arw|rw2|raf|orf|heic|heif|webp|bmp|sgi|iff)$/)
        return "image-seq-risk"
    if (ext ~ /^(wav|aif|aiff|bwf|mp3|aac|m4a|flac|opus|wma|ac3|dts|caf)$/)
        return "audio"
    if (ext ~ /^(xml|fcpxml|fcpxmld|prproj|aep|drp|avp|avb|ale|edl|aaf|omf|srt|vtt|ass|smi|mhl|md5|sha256|json|csv|txt|pdf|doc|docx|zip|tar|gz|dmg|iso|pkg)$/)
        return "project/doc/arc"
    return "unknown"
}
{
    sz = $1 + 0; path = $2
    if (path == "") next
    n = split(path, parts, "/"); fname = parts[n]
    dot = 0
    for (i = length(fname); i > 1; i--) {
        if (substr(fname, i, 1) == ".") { dot = i; break }
    }
    ext = (dot > 1 && dot < length(fname)) ? tolower(substr(fname, dot + 1)) : "(none)"

    cnt[ext]++; tot[ext] += sz
    if (!(ext in minsz) || sz < minsz[ext]) minsz[ext] = sz
    if (sz > maxsz[ext]) maxsz[ext] = sz
    if (sz / (rate * 1e6) > timeout) over[ext]++
    if (path ~ /\.(fcpbundle|FCPBUNDLE)\//) fcp[ext]++
    all_files++; all_bytes += sz

    if (sz > 0) {
        sc = scnt[ext] + 0
        if (sc < samples) {
            sc++; scnt[ext] = sc; spath[ext, sc] = path; ssz[ext, sc] = sz
        } else {
            mi = 1
            for (k = 2; k <= sc; k++) if (ssz[ext, k] < ssz[ext, mi]) mi = k
            if (sz > ssz[ext, mi]) { spath[ext, mi] = path; ssz[ext, mi] = sz }
        }
    }
}
END {
    for (ext in cnt) {
        cat = classify(ext)
        avg = tot[ext] / cnt[ext]
        printf "%s\t%s\t%d\t%.0f\t%s\t%s\t%s\t%d\t%d\t%.0f\n", \
            ext, cat, cnt[ext], tot[ext], human(tot[ext]), human(avg), human(maxsz[ext]), over[ext]+0, fcp[ext]+0, avg > summary_out
        sc = scnt[ext] + 0
        for (k = 1; k <= sc; k++) {
            printf "%s\t%s\t%.0f\t%s\n", ext, cat, ssz[ext, k], spath[ext, k] > samples_out
        }
    }
    printf "__TOTAL__\t%d\t%.0f\t%s\n", all_files+0, all_bytes+0, human(all_bytes+0) > summary_out
}
' "$RAW_TSV"

SORTED_TSV="$TMP_DIR/sorted.tsv"
grep -v '^__TOTAL__' "$SUMMARY_TSV" | sort -t $'\t' -k4,4nr > "$SORTED_TSV"

{
    printf 'ext\tcategory\tfiles\ttotal_bytes\ttotal_human\tavg_human\tmax_human\tover_timeout\tin_fcpbundle\n'
    awk -F'\t' '{ printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", $1,$2,$3,$4,$5,$6,$7,$8,$9 }' "$SORTED_TSV"
} > "$REPORT" || { echo "cannot write the report: $REPORT" >&2; exit 1; }

printf '%-10s %-16s %8s %11s %10s %10s %8s %6s\n' "EXT" "CATEGORY" "FILES" "TOTAL" "AVG" "MAX" ">TIMEOUT" "FCP"
printf '%-10s %-16s %8s %11s %10s %10s %8s %6s\n' "----------" "----------------" "--------" "-----------" "----------" "----------" "--------" "------"
awk -F'\t' -v show_all="$SHOW_ALL" -v min_bytes="$((MIN_MB * 1000000))" '
{
    if (!show_all && $2 ~ /^(audio|project\/doc\/arc)$/ && ($4 + 0) < min_bytes) next
    printf "%-10s %-16s %8s %11s %10s %10s %8s %6s\n", $1, $2, $3, $5, $6, $7, $8, $9
}' "$SORTED_TSV"

TOT_LINE=$(grep '^__TOTAL__' "$SUMMARY_TSV")
echo "----------------------------------------------------------------------------------------"
printf 'Total files: %s (%s)   Symbolic links skipped: %s\n' \
    "$(echo "$TOT_LINE" | cut -f2)" "$(echo "$TOT_LINE" | cut -f4)" "$links"

TIMEOUT_MARK="$TMP_DIR/timed-out"   # there when the last run_30s was killed by its watchdog

run_30s() {
    local out="$1"; shift
    rm -f "$TIMEOUT_MARK"
    "$@" > "$out" 2>/dev/null < /dev/null &
    local pid=$!
    ( sleep 30; kill -0 "$pid" 2>/dev/null && : > "$TIMEOUT_MARK"
      kill -TERM "$pid" 2>/dev/null; sleep 2; kill -KILL "$pid" 2>/dev/null ) > /dev/null 2>&1 &
    local dog=$!
    wait "$pid" 2>/dev/null; local rc=$?
    pkill -P "$dog" 2>/dev/null; kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
    return "$rc"
}

# probe_with_bin <bin-dir> <file> -> "state|codec", state being:
#   ok          one frame decoded
#   fail        a video stream, but no frame could be decoded
#   no_video    ffprobe read the file and it has no video stream
#   unreadable  ffprobe could not read the file at all (says nothing about its streams)
#   timeout     ffprobe or ffmpeg was stopped after 30 s
probe_with_bin() {
    local bin_dir="$1" file="$2" rc demux vcodec
    local fp="$bin_dir/ffprobe" ff="$bin_dir/ffmpeg"
    local out="$TMP_DIR/p.out"
    run_30s "$out" "$fp" -v error -select_streams v:0 \
        -show_entries stream=codec_name:format=format_name -of default=nw=1:nk=0 "$file"
    rc=$?
    [ ! -e "$TIMEOUT_MARK" ] || { echo "timeout|-"; return; }
    demux=$(awk -F= '/^format_name=/{print $2; exit}' "$out")
    vcodec=$(awk -F= '/^codec_name=/{print $2; exit}' "$out")
    if [ -z "$vcodec" ]; then
        if [ "$rc" -eq 0 ] && [ -n "$demux" ]; then echo "no_video|-"; else echo "unreadable|-"; fi
        return
    fi
    # Past the first second, then (short clip) from the start. Not again after a timeout.
    if run_30s /dev/null "$ff" -nostdin -hide_banner -loglevel error -ss 1 -i "$file" -frames:v 1 -f null - || \
       { [ ! -e "$TIMEOUT_MARK" ] && \
         run_30s /dev/null "$ff" -nostdin -hide_banner -loglevel error -i "$file" -frames:v 1 -f null -; }; then
        echo "ok|$vcodec"
    elif [ -e "$TIMEOUT_MARK" ]; then
        echo "timeout|$vcodec"
    else
        echo "fail|$vcodec"
    fi
}

# Counts one probe result into the current extension's totals (st and vc are set from "state|codec").
tally() {
    st="${1%%|*}"; vc="${1#*|}"
    case "$st" in
        no_video)   novid=$((novid + 1));;
        timeout)    timeouts=$((timeouts + 1));;
        unreadable) unread=$((unread + 1));;
    esac
    [ "$vc" = "-" ] && return
    case ",$codecs," in *,"$vc",*) ;; *) codecs="${codecs:+$codecs,}$vc";; esac
}

if [ -n "$PROBE" ]; then
    echo
    echo "=== Compatibility Probe (sample up to $SAMPLES files per candidate extension) ==="
    printf '%-10s %-16s %-14s %-14s %-18s %s\n' "EXT" "CATEGORY" "P5_FFMPEG" "CUSTOM_FFMPEG" "CODECS_SEEN" "VERDICT"
    printf '%-10s %-16s %-14s %-14s %-18s %s\n' "----------" "----------------" "--------------" "--------------" "------------------" "----------------"

    MIN_BYTES=$((MIN_MB * 1000000))
    CANDS=$(awk -F'\t' -v minb="$MIN_BYTES" '
        $2 ~ /^(typical|in-survey|survey-prop-raw|video-candidate|prop-raw)$/ || ($2 == "unknown" && ($4 + 0) >= minb) {
            print $1 "\t" $2
        }' "$SORTED_TSV")

    REC_BOTH=""; REC_CUSTOM_ONLY=""; WARN_NOVID=""; WARN_UNREAD=""; WARN_TIMEOUT=""; UNSUP=""
    if [ -n "$CANDS" ]; then
        while IFS=$'\t' read -r ext cat; do
            [ -z "$ext" ] && continue
            p5_ok=0; p5_tot=0; cu_ok=0; cu_tot=0; novid=0; unread=0; timeouts=0; p5_timeouts=0; codecs=""
            while IFS=$'\t' read -r s_ext _ _ s_path; do
                [ "$s_ext" = "$ext" ] || continue
                if [ "$HAVE_P5" -eq 1 ]; then
                    tally "$(probe_with_bin "$P5_BIN" "$s_path")"
                    p5_tot=$((p5_tot + 1))
                    [ "$st" = "ok" ] && p5_ok=$((p5_ok + 1))
                    [ "$st" = "timeout" ] && p5_timeouts=$((p5_timeouts + 1))
                fi
                if [ "$HAVE_CUSTOM" -eq 1 ]; then
                    tally "$(probe_with_bin "$CUSTOM_BIN" "$s_path")"
                    cu_tot=$((cu_tot + 1))
                    [ "$st" = "ok" ] && cu_ok=$((cu_ok + 1))
                fi
            done < "$SAMPLES_TSV"

            p5_str=$([ "$HAVE_P5" -eq 1 ] && echo "$p5_ok/$p5_tot" || echo "-")
            cu_str=$([ "$HAVE_CUSTOM" -eq 1 ] && echo "$cu_ok/$cu_tot" || echo "-")
            tried=$((p5_tot + cu_tot))
            verdict="UNSUPPORTED"
            if [ "$tried" -eq 0 ]; then
                verdict="EMPTY (0-byte files)"
            elif [ "$p5_ok" -gt 0 ]; then
                verdict=$([ "$novid" -gt 0 ] && echo "ADD (skip no-video)" || echo "ADD (P5 ok)")
                [ "$cat" != "typical" ] && REC_BOTH="$REC_BOTH .$ext"
            elif [ "$cu_ok" -gt 0 ]; then
                verdict=$([ "$novid" -gt 0 ] && echo "ADD via custom (skip no-video)" || echo "ADD (needs custom ffmpeg)")
                [ "$p5_timeouts" -gt 0 ] && verdict="ADD via custom (P5 timed out)"
                [ "$cat" != "typical" ] && REC_CUSTOM_ONLY="$REC_CUSTOM_ONLY .$ext"
            elif [ "$timeouts" -gt 0 ]; then
                verdict="TIMED OUT (not judged)"
            elif [ "$novid" -eq "$tried" ]; then
                verdict="NO_VIDEO_STREAM"
            fi
            [ "$novid" -gt 0 ] && WARN_NOVID="$WARN_NOVID .$ext"
            [ "$unread" -gt 0 ] && WARN_UNREAD="$WARN_UNREAD .$ext"
            [ "$timeouts" -gt 0 ] && WARN_TIMEOUT="$WARN_TIMEOUT .$ext"
            [ "$verdict" = "UNSUPPORTED" ] && UNSUP="$UNSUP .$ext"

            printf '%-10s %-16s %-14s %-14s %-18s %s\n' \
                "$ext" "$cat" "$p5_str" "$cu_str" "${codecs:--}" "$verdict"
        done <<< "$CANDS"
    fi

    echo
    echo "Recommendations:"
    echo "  Works with P5 ffmpeg             :${REC_BOTH:- (none beyond mov/mp4)}"
    echo "  Needs custom ffmpeg (fallback)   :${REC_CUSTOM_ONLY:- (none)}"
    [ -n "$WARN_NOVID" ] && echo "  Has audio/data-only files        :$WARN_NOVID (vid2mos should skip empty v:0)"
    [ -n "$WARN_UNREAD" ] && echo "  Has files ffprobe cannot read    :$WARN_UNREAD (damaged, or not a format it knows)"
    [ -n "$WARN_TIMEOUT" ] && echo "  Has files that timed out (30 s)  :$WARN_TIMEOUT (slow read; try again when storage is quiet)"
    [ -n "$UNSUP" ] && echo "  Unsupported by tested ffmpeg(s)  :$UNSUP"
fi
echo "Report          : $REPORT"
