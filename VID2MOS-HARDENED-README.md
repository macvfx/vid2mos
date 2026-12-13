# vid2mos-hardened.sh

Part of [vid2mos](README.md): see the main page for the other tools.

The preview script in detail: what it fixes, its settings, test mode, installing it for Archiware
P5, and what has been tested.

## Why

With the original script, a failed preview left almost no trail, and some inputs failed
silently:

- On clips shorter than the 10 s seek point, ffmpeg writes no file, yet the script still printed
  the output path and exited 0. In a test on 7 real camera clips (3.7 s to 10.7 s) the original
  produced a preview for 1 of 7; this version produced 7 of 7.
- When the script could not run, the P5 server log said only that it could not execute the script,
  with no host and no reason, so there was no way to tell which machine ran it.
- A missing frame count (MXF, MPEG-TS, still images) caused a division error and no preview.

## What is different

- **Every run is logged**: host, user, pid, input, result and seconds, to one file per day,
  `vid2mos-YYYY-MM-DD.log`, in `/var/log` when writable (P5 runs the script as root), otherwise
  `/tmp`. Old days are pruned after 30 days. Each run also goes to the system log through `logger`.
- A `START` line is written first, so a run with no later `OK` or `FAIL` is one that hung or was
  killed.
- **Honest results**: no JPEG means exit 1 and nothing on stdout. A timeout is logged as a timeout
  only when the watchdog really fired.
- **Watchdogs** on ffprobe (30 s) and ffmpeg, and every tool reads stdin from `/dev/null`,
  so an offline or slow source cannot hang the run or hold P5's pipes open.
- **A limit that fits the file** (1.3.0, doubled in 1.4.3): ffmpeg gets 120 s plus 1 s per 50 MB
  of file, at most 2 hours. A 1 GB file gets 140 s, a 60 GB file 22 minutes, a 218 GB file 75
  minutes, files from about 354 GB up the full 2 hours. `VID2MOS_TIMEOUT=none` (or `0`) runs
  ffmpeg with no limit, for a run by hand. See [RETRY-AND-SIZE-README.md](RETRY-AND-SIZE-README.md) for the numbers behind it.
- **Short clips and stills** retry without a seek instead of producing nothing.
- **Files that cannot have a preview are named** (1.4.1): `source is empty (0 bytes), not previewed`,
  `no video stream (sound only), not previewed`, and a file ffmpeg cannot open is not tried twice.
- **Video tags ffmpeg does not know** (1.4.2): Canon XF-AVC Intra rewrapped in MOV tags its H.264
  track `xfia`, which ffmpeg reports as codec `none`. The script reads the tag and decodes such a
  track as H.264; `VID2MOS_FORCE_DECODERS="tag=decoder"` adds other pairs. An unknown tag is named in
  the failure instead of `none`.
- **A second ffmpeg for codecs P5's cannot read** (1.4.0): Archiware's bundled ffmpeg 7.1 is built
  without some decoders, PNG among them, so PNG-codec movies (common from After Effects) always
  failed with `ffmpeg failed (rc=234)`. When ffmpeg says it has no decoder for the file, the run is
  tried once more with `/usr/local/bin/ffmpeg` and `ffprobe` if both are installed, and the `OK`
  line ends `fallback="/usr/local/bin/ffmpeg" codec=png`. Without one, the reason names the codec:
  `ffmpeg has no decoder for png (rc=234), no fallback ffmpeg in /usr/local/bin`. No other failure
  triggers it. `VID2MOS_FALLBACK_BIN_DIR` picks another folder, or turns it off when set empty;
  `--selftest` prints `fallback_ffmpeg=`.
- **Frame count fallback**: `nb_frames`, then duration x frame rate, then the first frames.
- **Optional shared copy of the log**: set `VID2MOS_SHARED_DIR` and every log line is also written to
  `vid2mos-<host>-YYYY-MM-DD.log` there, so one monitor can read every machine's runs from one place.
  The copy is written in the background and can never delay or fail a run, even if the share is
  stale or unmounted. Lines can land slightly out of order, so pair START with OK/FAIL by host and pid.
- **Pre-flight checks**: `--version`, and `--selftest [path]`, which checks ffmpeg, ffprobe, the temp
  and log folders, the shared folder and (optionally) that a source path is readable. It prints
  `key=value` lines and ends with `result=PASS` or `result=FAIL`.
- **Unique output names** (a short hash of the input path), so same-named files in different
  folders do not overwrite each other.

The contract with P5 is unchanged: argument = path of the video; stdout = only the path of the
JPEG, on success; stderr empty; exit 0 or 1.

## Standalone use

```bash
./vid2mos-hardened.sh -v /path/to/video.mov     # -v echoes the log line to stderr
```

It needs `ffmpeg` and `ffprobe`. By default they are taken from `/usr/local/aw/bin` (the P5
install), or from `$AWPST_SRV_HOME/bin` when P5 sets it. For any other install, point
`VID2MOS_BIN_DIR` at the folder that holds them, or name each one with `VID2MOS_FFMPEG` and
`VID2MOS_FFPROBE` (1.2.0), for example to try another ffmpeg with P5's own ffprobe.

Optional environment variables: `VID2MOS_BIN_DIR`, `VID2MOS_FFMPEG`, `VID2MOS_FFPROBE`,
`VID2MOS_TMP` (output folder, default `/tmp`), `VID2MOS_LOG_DIR`, `VID2MOS_KEEP_DAYS`, `VID2MOS_LOG_MAX_BYTES` (rotate at, default 20 MB),
`VID2MOS_LOG` (one fixed file), `VID2MOS_TIMEOUT` (one fixed ffmpeg limit, replacing the scaled
one; `none` or `0` = no limit, 1.4.3), `VID2MOS_TIMEOUT_BASE` / `VID2MOS_TIMEOUT_RATE` /
`VID2MOS_TIMEOUT_MAX` (the scaled limit: 120 s, 50 MB per second, 7200 s; 100 MB and 3600 s
before 1.4.3), `VID2MOS_PROBE_TIMEOUT`, `VID2MOS_SHARED_DIR`,
`VID2MOS_FALLBACK_BIN_DIR` (1.4.0: second ffmpeg folder, default `/usr/local/bin`, empty = off),
`VID2MOS_FORCE_DECODERS` (1.4.2: extra `tag=decoder` pairs for tracks ffmpeg reports as `none`),
`VID2MOS_MODE` (`test`, as `--test`), `VID2MOS_FOLLOW_SYMLINKS` (`1` = preview what a symbolic
link points to; by default, since 1.2.1, a link is logged as "source is a symbolic link, not previewed").

**Synology `@eaDir` folders (1.4.4).** A Synology NAS keeps its own thumbnails in `@eaDir` folders,
under the media's names and extensions, so they look like video to P5. A file whose path has an
`@eaDir` folder fails at once, without ffprobe or ffmpeg, as "source is in a Synology @eaDir
folder, not previewed". P5 still archives those files: add `@eaDir` to the archive plan's
exclusions so they never reach the index. `batch-vid2mos.sh` and `size-survey.sh` leave the
folders out too, as `type-survey.sh` already did.

## Test mode (1.2.0)

Testing on a machine that also makes P5's previews should not add runs to P5's log, which is
what P5 Preview Monitor and `vid2mos-log-summary.sh` read. `--test` (or `VID2MOS_MODE=test`)
makes the same preview with the same output, but:

- logs to `VID2MOS_LOG`, else `vid2mos-test-YYYY-MM-DD.log` in the output folder; never the daily
  log folder, the shared folder or the system log
- writes previews to `/tmp/vid2mos-test-<user>` unless `VID2MOS_TMP` is set
- tags every line `mode=test`, which readers skip

```bash
./vid2mos-hardened.sh --test -v /path/to/video.mov
VID2MOS_FFMPEG=/usr/local/bin/ffmpeg ./vid2mos-hardened.sh --test -v /path/to/video.mov
```

## Use with Archiware P5

The quickest way, on each machine that may generate previews:

```bash
sudo ./prepare-client.sh                       # install, then self-test
./prepare-client.sh --check                    # report only, change nothing
sudo ./prepare-client.sh --source /path/to/a/video.mov    # also check a source can be read
```

It installs the copy beside it to `/Library/Scripts/vid2mos-hardened.sh` (owner root, mode 755, no
quarantine flags), keeps any different earlier copy as `.previous`, checks ffmpeg and ffprobe, runs the
script's `--selftest` and, as root, reports whether Remote Login is on. It never changes P5's settings,
turns on Remote Login or touches SSH keys: it prints those as next steps.

To do it by hand, install it under a new name and leave the original in place:

```bash
sudo cp vid2mos-hardened.sh /Library/Scripts/vid2mos-hardened.sh
sudo xattr -c /Library/Scripts/vid2mos-hardened.sh
sudo chmod 755 /Library/Scripts/vid2mos-hardened.sh
```

Then point P5's preview script setting at that path.

### As a package, with Munki or another Mac management tool

Where the clients are already managed, a package does the same install on every client in one
step, and updates them the same way. `build-pkgs.sh` makes two, in `./build`:

```bash
./build-pkgs.sh                                  # both packages, unsigned
./build-pkgs.sh --only script                    # just the preview script
./build-pkgs.sh --id-prefix com.example.vid2mos --output-dir /path/to/builds
```

| Package | Installs | Version |
|---|---|---|
| `vid2mos-hardened-<version>.pkg` | `/Library/Scripts/vid2mos-hardened.sh`, the script P5 runs | the script's `VERSION`, e.g. `1.4.3` |
| `vid2mos-tools-<version>.pkg` | the testing and survey scripts in `/Library/Scripts/vid2mos-tools/`, with their own copy of the script, which `batch-vid2mos.sh` and `test-vid2mos.sh` use | the script's version plus the number of commits that changed these files, e.g. `1.4.3.19` |

Every file is copied without extended attributes (no quarantine or provenance flag), made mode 755
and packaged owned by root:wheel; the install folders stay 755. The script then opens each package
it built and checks exactly that, and writes a `.sha256.txt` beside it. Because the version comes
from the files, Munki sees each new script, or a changed tool, as an update. It warns when the
files have uncommitted changes, which the version would not show.

`--id-prefix` sets the identifiers (`PREFIX` and `PREFIX.tools`; default
`com.github.macvfx.vid2mos`). Keep it the same from one version to the next: it is the receipt
`pkgutil --pkg-info` reports on each machine. If you already deploy the script in a package of your
own, use that package's identifier.

Unsigned packages are fine for Munki, which installs as root with no Gatekeeper check. For a signed
and notarized package, `--sign` hands each payload to `build-sign-notarize-pkg.sh` from
mac-release-kit (`MAC_RELEASE_KIT` names its folder), which needs a Developer ID Installer identity
in `MAC_PKG_SIGN_IDENTITY`.

Then `munkiimport` the package and make it available to the preview clients (and the P5 server, if
it makes previews). After Munki has run, confirm the version on each machine with `sudo
/Library/Scripts/vid2mos-hardened.sh --selftest` there, or the Versions card in P5 Preview Monitor,
which reads every machine's script version over SSH. A package does not change P5's preview script
setting; set it once, as above.

**Install it on every machine that may generate previews.** In my tests, when a P5 client was
enabled for preview generation, the server ran none of the previews itself; all runs were in the
client's log. A client that lacks the script, or cannot read the source path, produces the
"couldn't execute" warnings. The `host=` field in each log line shows which machine ran each
preview.

Check a machine before a job (no preview is made and no log line is written):

```bash
/Library/Scripts/vid2mos-hardened.sh --selftest /path/to/a/source/file
```

Read the logs (totals per host, runs per minute, unfinished runs, latest failures) with:

```bash
sudo ./vid2mos-log-summary.sh                      # every vid2mos log in /var/log and /tmp
sudo ./vid2mos-log-summary.sh --since "2026-11-22 09:00"
```

## Tested

- `test-vid2mos.sh`: every check passes on synthetic media with P5's bundled ffmpeg 7.1 and macOS's stock `/bin/bash` 3.2.
- A real Archive job on P5 8.0.6 (macOS): previews created, no warnings in the server log.
- A P5 preview client with a read-only source mounted: all runs logged OK and the previews
  appeared in the P5 web interface.
- At scale: a real job of 2,640 files across three preview clients ran to the end. P5 loaded 2,254
  and skipped 386; the clients' failed counts matched the server's warnings, and every failure was
  logged with its reason.
- A script P5 cannot start on a client (a missing script path gives `couldn't execute`, as the
  earlier test showed): on a real server P5 logged that warning for each file and carried on.
  Batches with hundreds of those warnings (up to 1,909 in one batch) finished and skipped the
  previews, so the server does not wait forever. The cause of each of those was not checked. One
  batch with 257 such warnings never logged a finish and the reason is unknown.

Not tested: a preview client dropping off the network in the middle of a job.
