# P5 Preview Monitor 0.4.1 (build 62), pre-release

JPEG previews get a stricter check before they go to P5, and Diagnostics now shows each request the app makes to P5.
Requires macOS 14 or later. Your settings and SSH setup are kept.

Pre-release, provided as is, with no support.

## New

- **Previews are fully checked before P5 gets them.** Each JPEG is decoded completely, both in **Attach a JPEG…** and
  in **Review previews + metadata…**. A damaged or cut-off image that loses part of the picture is refused, and nothing
  is sent. The limits are 50 MB, 8,192 pixels per side and 16 megapixels.
- **The image you reviewed is the one that is sent.** If the file changes after you review it, the update stops and
  asks you to select it again.
- **P5 request log.** **Help ▸ Diagnostics…** has a line for each P5 request: the server, client, index and file name,
  P5's answer, and how long it took. Type `rest` in **Filter** to see only these. Passwords and folder paths are not
  written.
- **Fill metadata names the step that failed**, with a **Diagnostics…** button beside the message.
- **Sanitized for sharing** also removes P5 client and index names, file names and P5's message from these lines. It is
  on by default. Read an export before you share it.

## Fixed

- In **Attach a JPEG…**, cancelling **Choose JPEG…** no longer discards the JPEG you had already chosen.

## Good to know

- A preview review left unfinished in 0.4.0 needs to be prepared again if its image is over the new limits.
- A JPEG that passes the check can be decoded. That does not show that the original video is healthy, or that P5
  displays the preview.

## What to test

- In **Attach a JPEG…**, choose a file, press **Choose JPEG…** again and cancel. The first choice stays.
- Connect in **Fill metadata…**, then look for the `rest` lines in **Diagnostics…**.
- Export with **Sanitized for sharing** on, and check that no server, client, index or file names are left.
