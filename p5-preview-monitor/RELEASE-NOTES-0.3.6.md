# P5 Preview Monitor 0.3.6 (build 40), pre-release

Finds out why a file gets no preview, and records retry results in Diagnostics. Built alongside `vid2mos-hardened.sh` 1.4.2,
which makes previews of Canon XF-AVC Intra movies rewrapped in MOV: install 1.4.2 on the P5 server and every preview
client. Requirements and install are otherwise unchanged from `RELEASE-NOTES-0.3.0.md`.

Pre-release, provided as is, with no support.

## New

- **Inspect files.** In Fix previews, select files and press **Inspect…** (up to 20). A retry's setup has **Inspect files
  and Terminal commands…**. The app asks the chosen machine, without changing anything, for each file:
  - whether it is there, a symbolic link, empty, or readable by the SSH user;
  - what `file` calls it;
  - what each ffprobe sees, codec and track tag;
  - whether each ffmpeg (P5's, `/usr/local/bin`, Homebrew) decodes one frame;
  - for a track tag vid2mos 1.4.2 maps (`xfia`), whether the named decoder works.

  One sentence says what it means: a problem with the file, decodes with P5's ffmpeg, decodes only with another ffmpeg, a
  track tag decoded by vid2mos 1.4.2, or a tag no ffmpeg knows. **Details** shows each tool's output.
- **Terminal commands.** The Inspect window copies the same check for Terminal, from this Mac over ssh or on the machine
  itself, optionally as root with sudo (as P5 runs previews), and a no-limit preview run of the installed script.
- **Retries in Diagnostics.** Each retry adds a line when it ends ("client 1: retry ended, 28 file(s) with Local: 0 made a
  preview, 28 did not (28 no decoder, tag xfia)") and an error line per failed file with the reason and ffmpeg's last
  lines, folders removed. **Errors only** shows just those.
- **Track tags named.** A codec ffprobe does not know shows as `unknown (xfia)` in retry results, not just `unknown`.

## Fixes

- **"N line(s) not understood" climbed during a batch** of movies P5's ffmpeg could not decode. The script's own "trying
  /usr/local/bin/ffmpeg" line was not one the app knew; it and vid2mos 1.4.2's forced-decoder line are now understood.
- **Sanitized diagnostics numbered clients oddly**: three enabled clients of ten read client 8, 9 and 10. Enabled clients
  now come first.

## What to test

- Inspect a file that failed with "no decoder found for: none": the tag is named, and for `xfia` it says it decodes as
  h264.
- After installing vid2mos 1.4.2 on the clients, retry such files: the previews are made, and Diagnostics has the retry's
  end line.
- With Sanitized on, Diagnostics names the enabled clients client 1, 2, 3.
