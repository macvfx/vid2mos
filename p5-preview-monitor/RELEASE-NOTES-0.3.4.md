# P5 Preview Monitor 0.3.4 (build 38), pre-release

Shows which preview script and ffmpeg each machine has, and helps update an old script. Also includes 0.3.3, which was not
published on its own. Requirements and install are unchanged from `RELEASE-NOTES-0.3.0.md`. Best with `vid2mos-hardened.sh`
1.4.1 on the P5 server and every preview client.

Pre-release, provided as is, with no support.

## New

- **Versions card** on the Live tab: the server and each client in one table.
  - **Script**: `vid2mos-hardened.sh` at the script path in Settings.
  - **ffmpeg (P5)**: `/usr/local/aw/bin`, installed by P5. Previews use it.
  - **ffmpeg (/usr/local)**: `/usr/local/bin`, the build that Local retries and the script's fallback use.
  - **MP** and **HB**: MacPorts and Homebrew copies, shown only when a machine has one. They are not expected, and nothing here
    uses them.
- **Colours.** Green means exact: the latest published script, or the ffmpeg most machines have. Orange means close: behind the
  latest script, or another ffmpeg version. Red means very out of date or broken: a script older than 1.4.1, a missing ffmpeg, one
  that does not run, or an ffmpeg and ffprobe of different versions (shown as "7.1 / 6.1"). Grey is for information only. P5's
  ffmpeg and the `/usr/local` build are each compared across machines, never with each other. Hover a cell for the reason and
  the paths.
- **Fix…** beside an out-of-date script: the app downloads the latest script from this repo and checks it, copies it to `/tmp`
  on that machine over SSH, and shows the `sudo install` command to run there. For a machine the app cannot reach, it gives a
  `curl` command instead. The app never uses sudo and never writes to `/Library/Scripts`.
- Versions are read at launch and once a day. **Previews ▸ Check Versions Now** (⇧⌘R) reads them at once. The latest script
  version comes from this repo, with a plain request that carries nothing about you.
- Any version problem adds one short line to the banner, such as "Versions: script out of date on 2 machines".

## Fixes

- **Names with accents or other non-ASCII characters** in the server's warnings showed as escapes (`\xc3\xa9, accents.mov`).
  They now show as written ("é, accents.mov"), and Check in P5 looks up the real name.

## What to test

- A machine on an older script shows a red or orange Script cell. **Fix…**, then the install command on that machine, then
  **Check Now**: the cell turns green.
- An ffmpeg that differs from the other machines' shows orange. Hover the cell to see both version lines.
- A server-log warning for a file with an accented name shows the name as written.
