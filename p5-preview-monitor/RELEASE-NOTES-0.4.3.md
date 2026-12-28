# P5 Preview Monitor 0.4.3 (build 67), pre-release

A stopped restore now ends, and P5 can be reached over plain HTTP by a full DNS name. Requires macOS 14 or later. Your
settings and SSH setup are kept.

Pre-release, provided as is, with no support.

## Fixed

- **Stop restore finishes.** It stayed on *Still trying* until the app was quit, because P5 stops listing a job once it is
  cancelled. It now ends as **Stopped**, with a count of the files that arrived. A job cancelled in P5's own interface ends
  the same way.
- **A refused stop is reported.** When P5 refused to stop a restore, the button stayed on *Stopping…*, and a restore that then
  finished normally was recorded as stopped.
- **Plain HTTP works with a full DNS name.** macOS blocked an `http://` P5 address such as `p5.example.com`, and addresses
  outside the local network, such as some VPN addresses.

## Good to know

- Plain HTTP sends the P5 login unencrypted. Use TLS where you can.
- Files that arrived before a stop are kept.

## What to test

- Start a long restore and press **Stop restore**. It ends as Stopped within about 30 seconds.
- Start another and cancel it in P5. It also ends as Stopped.
- If P5 has a DNS name, use it with port 8000 and TLS off, then run **Check in P5**.
