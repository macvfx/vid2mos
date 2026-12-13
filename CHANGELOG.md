# Changelog

Earlier versions (1.0.0, 1.1.0) are described in the git history and the README.

## Unreleased

### Fixes
- **Synology `@eaDir` thumbnails were previewed as footage** (`vid2mos-hardened.sh` 1.4.4). A
  Synology NAS writes thumbnails into `@eaDir` folders under the media's own names and extensions,
  so a plan on a share counted them as video and ffmpeg spent a run on each, previewing a
  thumbnail or failing on an unreadable stub. A path with an `@eaDir` folder now fails at once,
  without ffprobe or ffmpeg, as `source is in a Synology @eaDir folder, not previewed`.
  `batch-vid2mos.sh` and `size-survey.sh` leave the folders out when walking a folder, as
  `type-survey.sh` already did. P5 itself still archives them: exclude `@eaDir` in the plan. 3 tests.

### Features
- **`build-pkgs.sh` builds installer packages** for Munki or another Mac management tool: one with
  the preview script (`/Library/Scripts/vid2mos-hardened.sh`, versioned as the script) and one with
  the testing and survey tools (`/Library/Scripts/vid2mos-tools/`, versioned as the script plus the
  commits that changed them, so a tool change alone is an update). Files are copied without
  extended attributes, mode 755, root:wheel, and each built package is opened and checked for
  exactly that. Unsigned by default; `--sign` uses mac-release-kit. Copying the script by hand left
  room for a quarantine flag or wrong mode on one client among many. 9 tests.

### Docs
- **Deploying with Munki.** `VID2MOS-HARDENED-README.md` has a section on installing and updating
  the script on every client through Munki or another Mac management tool, with `build-pkgs.sh`;
  the README points to it. 1.4.3 reached production clients in a package.

## 1.4.3

### Fixes
- **A 218 GB file timed out inside a P5 batch** after 2302 s, the 1.3.0 limit for its size (120 s
  plus 1 s per 100 MB). Run alone on a client the same file took 548 s; in the batch it shared the
  client and the storage with other files and passed 38 minutes. P5 cannot pass settings to the
  script, so the built-in limit is the only one its runs get. It is doubled: 120 s plus 1 s per
  50 MB, at most 7200 s (was 3600 s). Small files barely change (1 GB: 140 s, was 130 s), so a hung
  ffmpeg on an ordinary file is still caught in minutes; that file now gets 4480 s.
- **`VID2MOS_TIMEOUT=0` timed out at once** ("TIMED OUT after 0s"). `0` and `none` now mean no
  limit: ffmpeg runs without the watchdog, the OK line says `limit=none`, and `--selftest` prints
  `ffmpeg_timeout=none`. For runs by hand; P5's own runs keep the size-based limit.

- **Retry runner: a decoded tag read "unknown".** `vid2mos-test-runner.sh` wrote `unknown (xfia)` in
  the codec column even for files the script then decoded. A tag the script maps to a decoder
  (built in `xfia=h264`, plus `VID2MOS_FORCE_DECODERS`, same order) now reads `h264 (xfia)`; a tag
  nothing maps keeps `unknown (zzzz)`, which is the warning worth reading.

Tests: 181 checks pass with P5's ffmpeg 7.1 (new: the default rate, `none` and `0` with a slow
ffmpeg, the selftest line, the runner's codec column for a mapped and an unmapped tag).

## 1.4.2

### Fixes
- **Canon XF-AVC Intra in MOV got no preview.** The video track of these files (H.264 4:2:2 10-bit
  from a C300 Mark II, rewrapped in MOV) is tagged `xfia`, a tag no ffmpeg build so far knows, so
  ffmpeg reported `no decoder found for: none` with P5's 7.1 and with 9.0.2 alike. The video itself
  is plain H.264. When ffmpeg reports codec `none`, the script now reads the track's tag, and for a
  tag it knows to be another format's (built in: `xfia` = h264) runs the same ffmpeg once more with
  that decoder named. The log says `track tag xfia not recognised by …: decoding it as h264`, and the
  `OK` line ends `decoder=h264 tag=xfia`. `VID2MOS_FORCE_DECODERS="tag=decoder …"` adds pairs.
- **An unknown tag was reported as "none".** Failures now read `no decoder for none (video track tag
  zzzz not recognised)`, so the format can be looked up.
- **"no fallback ffmpeg in /usr/local/bin" when it was there.** The message also fired when the
  ffmpeg that failed already was `/usr/local/bin/ffmpeg` (a retry run with that ffmpeg chosen). It now
  says `…, which is already the fallback`, or `the fallback folder is P5's own`, and when the folder
  really lacks a usable pair it names the user who could not run it.

### Retry runner
- A codec ffprobe does not know is recorded with its tag: `unknown (xfia)` instead of `unknown`.

### Tests
- 13d: a real MOV retagged to an unknown tag (Motion JPEG, so any ffmpeg can make it), the forced
  decoder from the environment, a wrong decoder, decoder-name filtering; and `xfia` itself when the
  ffmpeg under test can encode H.264 (`--bin-dir /usr/local/bin`). 174 checks.

## 1.4.1

### Fixes
- **An empty file was tried like a movie.** Nothing checked for 0 bytes, so ffmpeg and ffprobe ran
  on it, twice, and it failed as `ffmpeg failed (rc=183)`. It now fails at once with `source is
  empty (0 bytes), not previewed`.
- **A file ffmpeg could not open was tried a second time.** The pass without a seek is for short
  clips; a file with no movie header (a cut-short render) fails the same way both times. It is
  skipped when ffmpeg says `Error opening input`. Invalid data met later, while decoding after the
  seek, is still tried without it.
- **A sound-only movie or MXF was a plain ffmpeg failure.** After a failure, a file with sound and
  no picture is now named: `no video stream (sound only), not previewed`.
- Tests: 9 more.

## Unreleased tools (2026-11-28)

`vid2mos-hardened.sh` was unchanged by these (1.4.0 then).

### Features
- **`type-survey.sh`**: surveys every file extension under a folder and, with `--probe`, tries
  samples with P5's ffmpeg and a custom one. See `TYPE-SURVEY-README.md`.

### Fixes
- **`type-survey.sh`: a file ffprobe could not read was called "no video".** An empty codec was
  taken to mean no video stream, but it is also empty when ffprobe fails or times out. So an
  unknown format or a damaged file came back `NO_VIDEO_STREAM` and was listed as audio-only. The
  probe now tells unreadable, timed out and really no video apart; the README lists each verdict.
  A decode that timed out is no longer tried a second time.
- **`type-survey.sh`: a folder given as a symbolic link found 0 files**, because `find` does not
  follow its starting point without `-H`. Links inside the folder are still not followed.
- **`type-survey.sh` and `size-survey.sh`: an option with no value after it looped forever**
  (`shift 2` with one argument left shifts nothing). It now exits 2.
- **`type-survey.sh`: 0-byte files.** A type with only empty files was `UNSUPPORTED` without being
  tried, and a folder of only empty files printed "No such file" for the samples list that was
  never written. Both now say `EMPTY (0-byte files)`.
- **`type-survey.sh`: a report that could not be written** still exited 0 and named the report. It
  is now checked before the survey starts, and exits 2.
- Tests: type-survey.sh, 16 checks, and 1 for size-survey.sh (155 in all).

## 1.4.0

### Changes
- **A second ffmpeg for codecs P5's ffmpeg cannot decode.** Archiware's bundled ffmpeg 7.1 has no
  PNG decoder, so every PNG-codec movie (After Effects renders, here two 15 s 1920x1080 and
  1200x1200 assets) failed with `ffmpeg failed (rc=234)` on every client, every time: ffmpeg's own
  log says `Decoding requested, but no decoder found for: png`. Reproduced with a synthetic PNG
  movie, with and without alpha: P5's ffmpeg fails, ffmpeg 9.0.2 in `/usr/local/bin` makes the
  preview in a second. When ffmpeg's log names a missing decoder (ffmpeg 7+ and the older
  `Decoder (codec X) not found` wording), the run is tried once more with
  `$VID2MOS_FALLBACK_BIN_DIR/ffmpeg` + `ffprobe`, default `/usr/local/bin`, only when both are
  there. Any other failure, and a timeout, never triggers it.
- The log says what happened: `no decoder for png in /usr/local/aw/bin/ffmpeg: trying
  /usr/local/bin/ffmpeg`, then an `OK` line ending `fallback="/usr/local/bin/ffmpeg" codec=png`.
  A failure names the codec instead of a bare return code: `ffmpeg has no decoder for png
  (rc=234), no fallback ffmpeg in /usr/local/bin` (or `fallback off`, or `failed ... with the
  fallback ...`). `--selftest` prints `fallback_ffmpeg=` and its version; a missing fallback is
  never a FAIL.
- `vid2mos-test-runner.sh` turns the fallback off, so a retry row's toolchain is always the ffmpeg
  that made (or failed to make) its preview; its next-toolchain mode does the same job in view.
- Tests: section 13c, 11 checks (138 in all).

## 1.3.0

### Changes
- **The ffmpeg limit grows with the file.** It was a flat 120 s, which no large file can meet: the
  mosaic decodes the whole file, and six 46-63 GB ProRes files that had timed out in a real P5 job
  each needed 176-303 s when retried. The limit is now 120 s plus 1 s per 100 MB, at most 3600 s
  (`VID2MOS_TIMEOUT_BASE`, `VID2MOS_TIMEOUT_RATE`, `VID2MOS_TIMEOUT_MAX`). 100 MB/s is about half
  the slowest rate measured, leaving room for several clients reading the share at once; the hour
  ceiling keeps a stuck read from holding a P5 preview slot for longer. `VID2MOS_TIMEOUT` still
  sets one fixed limit, so the test runner's `--timeout` is unchanged.
- **A timeout is not tried again without the seek.** The second pass exists for short clips and
  stills; after a timeout it only read the whole file again and doubled the time lost.
- The timeout reason now says how the limit was set, e.g.
  `ffmpeg TIMED OUT after 720s and was killed (limit for 62.7 GB, rc=143)`, the `OK` line carries
  `limit=Ns`, and `--selftest` prints `ffmpeg_timeout=`.

## Tools added after 1.2.1

### Features
- **`inspect-movies.sh`** ([guide](INSPECT-MOVIES-README.md)): reads a text list of movie paths,
  surveys every entry first (name, path, size, `file` type, ExifTool and ffprobe metadata), then,
  unless `--survey`, copies each one (or reads it in place with `--skipcopy`), decodes the first
  30 s (`DECODE_SECONDS`, `0` = all of it), makes a preview with the script in test mode and
  hashes it. Every command's output and exit code is kept per file in a new
  `movie-inspection.XXXXXX` folder; nothing is deleted. macOS `/bin/bash` 3.2 compatible.
  The README linked it from 1.3.0 before the files were committed.
  - Fix before its first commit: `DECODE_SECONDS=0` stopped the whole run at the first file under
    macOS bash 3.2 (`decode_args[@]: unbound variable`), because `set -u` treats an empty array
    as unset there; the run's `state` was left at `running`. Expanded with the 3.2-safe
    `${decode_args[@]+"${decode_args[@]}"}`.
  - **Each unusable entry now says why.** "Not a readable regular file" covered a missing file,
    a broken symbolic link, a folder, a pipe and a permission problem alike, because `-f` and
    `-r` follow links. Links are checked first (`Broken symbolic link -> TARGET`), then the rest
    get their own reason: `File not found`, `Is a folder, not a file`, `Not a regular file`,
    `Not readable by USER (permissions)`. A Finder alias, which passed as a file before, fails
    with `Finder alias, not the movie`. A working link is shown as `Link: -> TARGET`, and
    `survey.tsv` gains a `link_target_shell_quoted` column.
- **`vid2mos-test-runner.sh`**: runs the preview script over a list of files with one or more
  labelled ffmpeg + ffprobe builds (`--mode script|fallback|matrix`), a chosen limit
  (`--timeout S|none`), previews kept in the run folder or a review folder. Writes
  `results.tsv` (one row per file per build, with size, codec, dimensions, duration and the
  failure reason), `state`, the run's own test-mode log and each failure's ffmpeg log. Stops after
  the current file with `DIR/stop`, or at once on TERM, killing the ffmpeg it started. Started
  detached by P5 Preview Monitor 0.3.0 build 18 ("Retry failed files"). Results are TSV, not the
  JSON Lines the client-tests plan named: simpler to write safely from a shell.
- **`size-survey.sh`**: sizes every video file under a folder and summarises them, with the read
  time each needs at a given speed and how many exceed the timeout. Symbolic links are counted
  apart.

### Finding
- The preview decodes the whole file from the seek point, so its time grows with the file's
  length; with files of hundreds of gigabytes the 120 s default cannot be enough. A timeout also
  costs about twice the limit, because the script retries once without the seek. Both are
  changed in 1.3.0.

## 1.2.1

### Changes
- **Symbolic links are not previewed.** A source that is a symbolic link fails at once, without
  running ffprobe or ffmpeg, with the reason `source is a symbolic link, not previewed`. P5 archives
  a link as a link, so a preview of what it points to would not belong to the entry; and the links
  inside Final Cut Pro libraries (`Original Media`) were among the files failing with
  `ffmpeg failed (rc=234)` on a real job. P5 still gets "no preview" (exit 1), but the log now says
  why, and P5 Preview Monitor 0.3.0 build 15 keeps these out of redo lists. Real files inside a
  library are not links and are previewed as before. `VID2MOS_FOLLOW_SYMLINKS=1` restores the old
  behaviour for manual tests (P5 itself cannot pass it).

### Fixes
- **A busy day's log lost lines.** At 5 MB the log moved to `.1` with `mv -f`, so a second
  rotation the same day overwrote the first, with every START and FAIL line in it (and with them
  the full paths of failed previews). A multi-terabyte job can pass 5 MB in a day. Rotation now
  happens at 20 MB (`VID2MOS_LOG_MAX_BYTES`) to the next free `.1`, `.2`, ... and never replaces
  one. P5 Preview Monitor 0.3.0 build 13 reads these rotations.

## 1.2.0

### Features
- **Test mode.** `--test` or `VID2MOS_MODE=test` makes the same preview with the same output
  contract, but logs only to `VID2MOS_LOG` (else a `vid2mos-test-YYYY-MM-DD.log` in the output
  folder), never to the daily log folder, the shared folder or the system log, and writes to
  `/tmp/vid2mos-test-<user>` by default. Every line carries `mode=test` before `pid=`, so readers
  that expect `user=U pid=N` (P5 Preview Monitor 0.3.0, `vid2mos-log-summary.sh`) do not take it
  for a P5 run.
- **Separate ffmpeg and ffprobe.** `VID2MOS_FFMPEG` and `VID2MOS_FFPROBE` name each tool and
  override `VID2MOS_BIN_DIR`, so another ffmpeg can be tried with P5's own ffprobe.
- The START line names the exact `ffmpeg=` and `ffprobe=` used (after `bin=`, which is kept), and
  `--selftest` prints `mode=`, both paths and the first line of each tool's `-version`.
- Leading options can come in any order (`--test -v <file>`).
- `batch-vid2mos.sh`: `--bin-dir`, `--ffmpeg`, `--ffprobe`; prints the script version and tools.

### Fixes
- **`batch-vid2mos.sh` wrote its test runs into the daily log P5's runs use**, so P5 Preview
  Monitor and the log summary counted them as P5 previews. Cause: it only redirected the log when
  `VID2MOS_LOG` was already set, otherwise it used the same daily default as P5's runs. It now
  runs the script in test mode, logs to `<report>.log`, and switches off the shared folder; with a
  1.1.0 script (no test mode) the log is still redirected, so the daily log stays clean either way.
- `vid2mos-log-summary.sh` skips `mode=test` lines.
- **`prepare-client.sh` printed `FIX` for a copy it was about to replace**, so an upgrade looked like
  a problem even though the next line said it was installed. Cause: the version check reported
  through the same "needs fixing" message in both modes. A normal run now says "replacing installed
  copy (1.1.0) with 1.2.0"; `FIX` appears only with `--check`, or when the install itself fails
  (which now also counts as a problem and exits 1, where before it was only a note).
