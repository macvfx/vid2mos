# P5 Preview Monitor 0.3.10 (build 44), pre-release

The Versions card can now fix what it finds for mdscraper and ffmpeg, as it already could for `vid2mos-hardened.sh`,
and its columns are grouped. No change to `vid2mos-hardened.sh`: 1.4.4 is the current script. Requirements and
install are otherwise unchanged from `RELEASE-NOTES-0.3.0.md`. 0.3.9 was not published; its change is included here.

Pre-release, provided as is, with no support.

## New

- **Fix… for mdscraper.** The app checks the latest published `mdscraper.sh` once a day, as it does for vid2mos
  (the `VERSION=` line on the public mdscraper repo's main branch, a plain request that carries nothing about you).
  A machine behind it is orange, with **Fix…** beside it:
  - The latest script is downloaded on this Mac and checked (`bash -n`, version, SHA-256).
  - **Copy to <machine>** puts it in `/tmp/mdscraper-<version>.sh` there and asks the copy its version.
  - You run the command it shows there: `sudo install -m 755 … /Library/Scripts/mdscraper.sh`.
  - For a machine this Mac cannot reach, the sheet gives a `curl` command to run there instead.
  - Offline, machines are compared with each other as before. mdscraper is optional, so it still never adds a line
    to the banner.
- **Fix… for ffmpeg: send a package.** An orange or red **P5** or **/usr/local** ffmpeg gets **Fix…**:
  - **Choose Package…** picks an installer package on this Mac. The sheet shows its size, SHA-256, signature, and
    whether its contents put `ffmpeg` in that column's folder (a warning, not a block).
  - **Copy to <machine>** puts it in `/tmp` there and checks the copy's SHA-256.
  - You run the command it shows there: `sudo installer -pkg … -target /`, followed by the new ffmpeg and ffprobe
    versions. **Check Now** then reads them on the card.
  - For P5's own ffmpeg, choose the package that installs it with the P5 client.
- **Versions card grouped.** The columns are now grouped as **ffmpeg** (P5, /usr/local, and MacPorts/Homebrew when
  a machine has them) and **Scripts** (vid2mos, mdscraper), still one row per machine.

The app never runs sudo and never writes to `/Library/Scripts` or `/usr/local` itself.

## What to test

- On a machine with an older mdscraper, **Fix…** copies the latest, and after installing it **Check Now** shows it
  green.
- On a machine with an orange ffmpeg, **Fix…** with your site's ffmpeg package copies it, the install command runs
  there, and **Check Now** shows the new version.
