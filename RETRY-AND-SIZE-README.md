# Sizing the timeout, and retrying failed files

Part of [vid2mos](README.md): see the main page for the other tools.

Covers `size-survey.sh`, `vid2mos-test-runner.sh` and `batch-vid2mos.sh`.

## Why big files time out

The mosaic is made with ffmpeg's `select` + `tile` filters, which decode every frame from the seek
point to the end of the file. A preview therefore costs at least one full read of the file, and a
file whose read alone takes longer than the limit can never get one. Up to 1.2.1 the limit was a
flat 120 s, and a timeout was tried once more without the seek, costing twice the limit.

Measured on a P5 server over 10GbE, one file at a time, with Archiware's ffmpeg: six 1080p ProRes
files of 46-63 GB (50-67 minutes each) that had all timed out at 120 s made their previews in
176-303 s, 175-333 MB/s. So 1.3.0 scales the limit with the file: 120 s plus 1 s per 100 MB
(half the slowest rate measured, for a real job where several clients read the share at once),
capped at 1 hour so a stuck read still ends, and a timeout is no longer tried again.

1.4.3 doubles it to 1 s per 50 MB, capped at 2 hours: a 218 GB file made its preview in 548 s run
alone on a client, but timed out at its 2302 s limit inside a P5 batch, where it shared the client
and the storage with other files. Half the alone-rate was not enough headroom for that. P5 passes
the script no environment, so to change these numbers for P5 runs edit the defaults near
`TIMEOUT_BASE` at the top of the script. `--selftest` prints the limit in use.

## `size-survey.sh`: which files are at risk

To see how many of a share's files are at risk:

```bash
./size-survey.sh /Volumes/Share/project --rate 400 --timeout 120 --report /tmp/sizes.tsv
```

`--rate` is the read speed to assume in MB/s (400 is a busy 10GbE share). `--probe` adds duration
and codec per file (slower).

## `vid2mos-test-runner.sh`: retry a list of files

To retry a list of files with a longer limit and a second ffmpeg, keeping the previews (this is also
what P5 Preview Monitor's "Retry failed files" starts on a client):

```bash
./vid2mos-test-runner.sh --run-dir /tmp/retry-1 --list /tmp/failed.txt --mode fallback \
    --toolchain Archiware=/usr/local/aw/bin/ffmpeg:/usr/local/aw/bin/ffprobe \
    --toolchain Local=/usr/local/bin/ffmpeg:/usr/local/bin/ffprobe \
    --timeout 1800 --jpeg-dir /Volumes/Share/preview-review
```

Results are in `/tmp/retry-1/results.tsv`, the script's log for the run in `run.log`, and
ffmpeg's error output for each failure in `ffmpeg/`. It runs the script in test mode: the
daily log and P5 are never touched.

## `batch-vid2mos.sh`: try a whole folder

`batch-vid2mos.sh` always runs the script in test mode and logs next to its report.
`--bin-dir`, `--ffmpeg` and `--ffprobe` choose the tools to test:

```bash
sudo ./batch-vid2mos.sh /Volumes/Share/folder --ffmpeg /usr/local/bin/ffmpeg --report /tmp/local-ffmpeg.tsv
```
