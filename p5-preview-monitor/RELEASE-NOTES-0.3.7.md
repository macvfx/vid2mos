# P5 Preview Monitor 0.3.7 (build 41), pre-release

Attaches a preview you made yourself, and names a track tag the script decodes. Built alongside `vid2mos-hardened.sh`
1.4.3, which doubles the size-based ffmpeg limit: install 1.4.3 on the P5 server and every preview client. Requirements
and install are otherwise unchanged from `RELEASE-NOTES-0.3.0.md`.

Pre-release, provided as is, with no support.

## New

- **Attach a JPEG you made.** A very large file can fail in the app's retry (the SSH user cannot read it) and in P5's own
  run (the time limit), yet make its preview when run by hand in Terminal with sudo and no limit. In Fix previews,
  select the one file and press **Attach a JPEG…**:
  - **On a machine**: give the JPEG's path, as the manual run printed it. The app reads it over SSH and changes nothing
    on the machine. The machine the file failed on is chosen for you.
  - **On this Mac**: choose the file.

  The app checks it is a whole JPEG under 50 MB, shows it with its size, and keeps a copy with the thumbnails.
  **Continue to Attach…** opens the usual Attach window, and the file moves to Done like a retry's preview.

  A run with sudo can leave a JPEG only root can read. The sheet says so and suggests `sudo chmod a+r` on it, or copying
  it somewhere the SSH user can read.

## Fixes

- **A track tag the script decodes read `unknown (xfia)`.** Retry results now show the decoder the script uses,
  `h264 (xfia)`. A tag no ffmpeg knows still reads `unknown (tag)`.

## vid2mos-hardened.sh 1.4.3

- **The size-based limit is doubled**: 120 s plus 1 s per 50 MB, at most 2 hours (was 1 s per 100 MB, at most 1 hour). A
  218 GB interview made its preview in 548 s on its own, but timed out at 2302 s during a P5 batch. P5 passes the script
  no settings, so the built-in limit is the one P5 runs get.
- **`VID2MOS_TIMEOUT=none` or `0` means no limit**, for a manual run. `0` used to time out at once.

## What to test

- Make a preview of a large file by hand, attach it with **Attach a JPEG…**, and check it shows in P5.
- Fetch a JPEG only root can read: the sheet explains why and how to fix it.
- Retry an `xfia` file: the codec column reads `h264 (xfia)`.
