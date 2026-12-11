# P5 Preview Monitor 0.3.5 (build 39), pre-release

Diagnostics you can share safely, several P5 jobs followed at once, and a better way to retry a very large file.
Requirements and install are unchanged from `RELEASE-NOTES-0.3.0.md`. Best with `vid2mos-hardened.sh` 1.4.1 on the P5 server
and every preview client.

Pre-release, provided as is, with no support.

## New

- **Sanitized diagnostics.** Help ▸ Diagnostics has **Sanitized for sharing**, on by default. Machines are renamed `server` and
  `client 1, 2…` in the order of Settings, and host names, SSH and REST users, this Mac's names, paths, quoted values, media file
  names, email and IP addresses are removed. The window shows exactly what **Copy** and **Export…** give. Names shorter than three
  characters are kept, because removing them would blank ordinary words.
- **Follow several P5 jobs.** An archive sent in parts is several P5 jobs. The jobs card now follows any number of them: **Follow
  too** adds one, **Follow all N** takes every running job shown. The server card names them all, and a preview batch made while
  they run is kept in History with every followed job, since P5 does not say which job a preview belongs to.
- **Retries run on a client first.** The retry sheet lists the preview clients before the P5 server and picks a client by
  default. Choosing the server shows a note that a long retry competes with P5.
- **Timed-out files start at No limit** in the retry sheet, with a note saying why.
- **Run it yourself in Terminal.** The retry sheet gives an `ssh` command that runs the installed script on the chosen machine in
  test mode, with the chosen time limit and ffmpeg, printing each step and keeping the machine awake. **As root with sudo** runs it
  as P5 does, for files the SSH user cannot read. The app copies the command; it never runs it.
- **Exported files start with the app's name**: `P5-Preview-Monitor-<kind>-<date and time>`, for failed previews, retries,
  attaches, Check in P5 and diagnostics.
- A **Diagnostics** button in the menu bar menu.

## Fixes

- **Menu bar buttons were cut off** ("Open D…", "Fix pr…"). Five buttons shared one narrow row; they are now in two rows, each
  as wide as its label, and long status lines wrap.

## What to test

- Help ▸ Diagnostics with **Sanitized for sharing** on: no machine, host or user name appears, and Export's file name ends in
  `-sanitized`.
- With two or more archive jobs running, **Follow all N**: the server card names every job, and History's batch lists them.
- Retry a file that timed out: a client is chosen and the limit is **No limit**. Copy the Terminal command and run it there.
