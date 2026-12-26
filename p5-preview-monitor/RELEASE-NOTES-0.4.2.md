# P5 Preview Monitor 0.4.2 (build 64), pre-release

Previews made from ProRes and similar video can be attached again. Requires macOS 14 or later. Your settings and SSH setup
are kept.

Pre-release, provided as is, with no support.

## Fixed

- **Good previews from ProRes, DNxHD and other 4:2:2 or 4:4:4 video are accepted.** The app refused them with *The JPEG
  is cut short or incomplete*, both in **Attach a JPEG…** and in **Review previews + metadata…**. A JPEG that really is cut
  off is still refused, and nothing is sent.

## Good to know

- If 0.4.1 or 0.4.0 refused a preview for this reason, select or prepare it again.
- A JPEG that passes the check can be decoded. That does not show that the original video is healthy, or that P5
  displays the preview.

## What to test

- In **Attach a JPEG…**, choose a preview made from ProRes video. It is accepted and shown.
- Choose a JPEG that is cut off. It is refused.
