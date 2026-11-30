# `type-survey.sh`

Part of [vid2mos](README.md): see the main page for the other tools.

Survey **every** file extension under a storage folder (not just `size-survey.sh`'s fixed list of 15 extensions), summarize counts, sizes, and read-time estimates, and optionally sample-probe candidate formats against both Archiware P5's bundled `ffmpeg` and your custom-compiled `ffmpeg`.

The goal is to discover what post-production video formats actually live on your storage and verify which additional extensions are safe to point `vid2mos-hardened.sh` (and Archiware P5's preview step) at.

---

## Quick Start

```bash
# 1. Fast read-only survey of all extensions (counts, total/avg/max size, >timeout count)
./type-survey.sh /Volumes/Archive/Projects

# 2. Survey + sample-probe candidate extensions against P5's ffmpeg and your custom ffmpeg
./type-survey.sh /Volumes/Archive/Projects --probe --custom-bin /usr/local/bin
```

If your custom-compiled `ffmpeg` and `ffprobe` live elsewhere (for example `/opt/homebrew/bin` or a custom prefix):

```bash
./type-survey.sh /Volumes/Archive/Projects \
    --probe \
    --samples 3 \
    --p5-bin /usr/local/aw/bin \
    --custom-bin /opt/homebrew/bin \
    --report /tmp/archive-types.tsv
```

---

## Options

| Flag | Default | Description |
|---|---|---|
| `--report FILE` | `/tmp/vid2mos-types-<time>.tsv` | Full tab-separated summary (always includes all extensions) |
| `--rate MBPS` | `400` | Read rate in MB/s for the `>TIMEOUT` column (matches `size-survey.sh`) |
| `--timeout S` | `120` | Read-time threshold in seconds (matches `vid2mos-hardened.sh`'s base limit) |
| `--probe` | off | Run `ffprobe` + a 1-frame `ffmpeg` decode on up to `--samples` files per candidate extension |
| `--samples N` | `3` | Max representative (largest non-empty) files to probe per extension |
| `--min-mb N` | `10` | Minimum total MB for `unknown` extensions to be probed (and for `audio` / `project/doc/arc` rows to appear in terminal output without `--all`) |
| `--p5-bin DIR` | `$AWPST_SRV_HOME/bin` or `/usr/local/aw/bin` | Folder containing P5's `ffmpeg` and `ffprobe` |
| `--custom-bin DIR` | `$VID2MOS_FALLBACK_BIN_DIR` or `/usr/local/bin` | Folder containing your custom-compiled `ffmpeg` and `ffprobe` |
| `--all` | off | Show all extensions in the terminal table (including small `audio` and `project/doc/arc` types) |

---

## Probe Verdicts

`--probe` answers "can at least one sample be decoded", so one good sample out of three is enough for `ADD`: read the `1/3` counts too. Probe results are printed in the terminal only, not written to the report.

| Verdict | Meaning |
|---|---|
| `ADD (P5 ok)` | P5's `ffmpeg` decoded a frame of at least one sample |
| `ADD (needs custom ffmpeg)` | Only the custom `ffmpeg` did |
| `ADD via custom (P5 timed out)` | The custom `ffmpeg` did; P5's was stopped after 30 s on at least one sample, so it was not fully judged |
| `... (skip no-video)` | As above, but some samples have no video stream |
| `NO_VIDEO_STREAM` | Every sample was read and none has a video stream |
| `UNSUPPORTED` | No sample could be decoded. If `ffprobe` could not read the file at all (damaged, or a format it does not know), the extension is also listed under "Has files ffprobe cannot read" |
| `TIMED OUT (not judged)` | Nothing decoded, and at least one call was stopped after 30 s. Try again when the storage is quiet |
| `EMPTY (0-byte files)` | Only 0-byte files of this type, so nothing to probe |

---

## Category Meanings

Extensions are case-folded to lowercase (`MOV` and `mov` are grouped together) and tagged relative to the rest of the `vid2mos` repo:

* **`typical`**: `mov`, `mp4` — the baseline formats normally enabled in P5.
* **`in-survey`**: `m4v`, `mxf`, `mkv`, `avi`, `mts`, `m2ts`, `ts`, `mpg`, `mpeg`, `wmv`, `webm` — already listed in `size-survey.sh` and good candidates for `vid2mos-hardened.sh`.
* **`survey-prop-raw`**: `r3d`, `braw` — listed in `size-survey.sh`, but standard FFmpeg builds usually lack RED/Blackmagic RAW SDK decoders. Verify with `--probe` before enabling.
* **`still-or-seq`**: `jpg`, `jpeg`, `png`, `tif`, `tiff` — included in `batch-vid2mos.sh`. Safe for standalone stills, risky if your storage has multi-thousand-frame render sequences (see notes below).
* **`video-candidate`**: Post/camera/legacy video wrappers (`m2v`, `vob`, `dv`, `dif`, `flv`, `f4v`, `asf`, `3gp`, `3g2`, `ogv`, `crm`, `cine`, `insv`, `lrv`, `360`, `y4m`, `ivf`, `gxf`, `lxf`, `wtv`, `nut`, `tod`, `mod`, `vro`, `m2t`).
* **`prop-raw`**: `ari`, `arx` — ARRI RAW; usually requires ARRI SDK tools rather than stock FFmpeg.
* **`image-seq-risk`**: `exr`, `dpx`, `dng`, `cin`, `tga`, `psd`, `psb`, camera RAW stills (`cr2`, `cr3`, `nef`, `arw`, etc.).
* **`audio` / `project/doc/arc` / `unknown`**: Non-video types, or unrecognized extensions. Any `unknown` extension totaling at least `--min-mb` (default `10` MB) is automatically included in `--probe` so unexpected camera/NLE formats aren't missed.

---

## Post-Production Notes Before Enabling New Types in Archiware P5

1. **P5's fallback vs. custom `ffmpeg` (`vid2mos-hardened.sh` 1.4.0)**
   * By default, `vid2mos-hardened.sh` runs `/usr/local/aw/bin/ffmpeg` first and only falls back to `VID2MOS_FALLBACK_BIN_DIR` (`/usr/local/bin`) when `ffmpeg` reports **"no decoder found"** (`missing_decoder()`).
   * If a newer container works in your custom `ffmpeg` because of a newer **demuxer** (rather than a missing codec decoder), P5's built-in `ffmpeg` may fail with a demuxer/format error that does *not* trigger fallback. In that case, either point `VID2MOS_BIN_DIR` (or `VID2MOS_FFMPEG`/`VID2MOS_FFPROBE`) directly to your custom build, or update `missing_decoder()` to also catch demuxer errors.

2. **Watch out for audio-only `.mxf` (Avid OP-Atom) and audio-only `.mov`**
   * If `--probe` prints `ADD (skip no-video)` or `NO_VIDEO_STREAM` for `.mxf`, you likely have Avid MediaFiles OP-Atom `*A1.mxf` audio tracks alongside `*V1.mxf` video tracks.
   * `vid2mos-hardened.sh` expects a video stream and logs `FAIL ... no video stream (sound only), not previewed` (from 1.4.1) for audio-only `.mxf` files unless skipped/filtered.

3. **Do not point `vid2mos` at image-sequence extensions**
   * Archiware P5 invokes preview scripts **once per archived file**. Pointing `vid2mos` at `.exr`, `.dpx`, `.ari`, or high-count `.tif`/`.png`/`.jpg` render sequences will spawn `ffmpeg` thousands of times per sequence.

4. **Check read-time vs. decode-time on heavy mezzanine formats**
   * `vid2mos-hardened.sh` uses `select` + `tile`, which decodes **every frame from `-ss 10` to the end of the file**. High-bitrate `.mxf` (XAVC-I, DNxHR HQX/444) or Uncompressed `.avi` files may pass a 1-frame `--probe` check yet still hit the scaled timeout (`120 s + 1 s per 100 MB`, max `3600 s`) on long clips.
   * Use `size-survey.sh` on any extension you plan to add to see its size distribution before changing P5.

5. **Case sensitivity and junk files**
   * `type-survey.sh` skips `._*` AppleDouble files, `.DS_Store`, and common NAS trash/index folders (`.Trashes`, `@eaDir`, `#recycle`, `.Spotlight-V100`, `.fseventsd`). Make sure P5's preview filter doesn't trip over uppercase camera card extensions (`.MOV`, `.MP4`, `.MXF`, `.MTS`) or `._*` resource forks.

---

## Verifying Candidates End-to-End

Once `type-survey.sh --probe` flags promising extensions, collect a few real sample paths (short, medium, and large/long) into a text file `/tmp/candidates.txt` and run a full mosaic comparison with `vid2mos-test-runner.sh`:

```bash
./vid2mos-test-runner.sh \
    --run-dir /tmp/type-test-1 \
    --list /tmp/candidates.txt \
    --mode matrix \
    --toolchain Archiware=/usr/local/aw/bin/ffmpeg:/usr/local/aw/bin/ffprobe \
    --toolchain Custom=/usr/local/bin/ffmpeg:/usr/local/bin/ffprobe \
    --keep-jpegs
```

Inspect `/tmp/type-test-1/results.tsv` and `/tmp/type-test-1/jpeg/` to confirm actual 4×3 mosaic quality, runtime, and color handling before adding the extensions in Archiware P5.
