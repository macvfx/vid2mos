# P5 Preview Monitor 0.3.8 (build 42), pre-release

Lets you dismiss a Needs attention line you have noted, and adds mdscraper to the Versions card. No change to
`vid2mos-hardened.sh`: 1.4.3 stays the current script. Requirements and install are otherwise unchanged from
`RELEASE-NOTES-0.3.0.md`.

Pre-release, provided as is, with no support.

## New

- **Dismiss a Needs attention line.** A line such as "Versions: ffmpeg differs or is broken on 2 machines" stayed in
  the banner even after you had noted it. Each attention line now has a ⓧ button:
  - The dismissal is written to the diagnostics log and kept across launches.
  - The line shows again if its text changes (for example "on 3 machines" instead of 2), or if it has been gone for
    10 minutes and the problem comes back.
  - **Show**, under the banner, brings dismissed lines back.
  - Notifications still go by every line found, so hiding a line never reads as "Previews recovered".
  - A stall cannot be dismissed.
- **mdscraper on the Versions card.** The version read (at launch, once a day, or with **Check Now**) also reads
  `/Library/Scripts/mdscraper.sh`, where its package installs it. The version comes from the script's `VERSION=` line,
  so the script is not run. An **mdscraper** column appears once any machine has it. It is green where the version
  matches most machines that have it, orange where it differs, and a grey "—" where it is not installed. mdscraper is
  optional, so it never adds a line to the banner.
- The **Script** column is now **vid2mos**, to tell it apart from mdscraper.

## What to test

- Dismiss a version line: the banner clears, the diagnostics log has a "Dismissed:" line, and the line stays hidden
  after a relaunch.
- Press **Show**: the line comes back.
- On a machine with mdscraper installed, the Versions card shows its version after **Check Now**.
