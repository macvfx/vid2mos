# P5 Preview Monitor 0.3.2 (build 36), pre-release

Files that can never have a preview are no longer offered for Restore or Retry. Requirements and install are unchanged
from `RELEASE-NOTES-0.3.0.md`. Best with `vid2mos-hardened.sh` 1.4.1 on the preview clients.

Pre-release, provided as is, with no support.

## Fixes

- **Empty files** (0 bytes) go straight to **Can't be fixed** after Check in P5 with its disk check. When the source is gone, or the
  disk was not checked, an entry too small to hold a movie (900 bytes or less in P5) is treated the same, so no tape is read for it.
- **A file ffmpeg cannot read** (rc=183) is offered one retry; if that fails too, it goes to Can't be fixed.
- **Both sizes are shown**, on disk and in P5, and the next step says what they mean: the same in both, or larger in P5, so the
  archived copy may be good.
- Empty and sound-only files named by `vid2mos-hardened.sh` 1.4.1 no longer count as "to fix" on the Live tab.
- Right-click ▸ **Retry Anyway…** still works. The Check in P5 CSV gains `disk_size_bytes` as its last column.

An empty or cut-short file is in the archive as it is. Look for a good copy before its source is deleted.

## What to test

- In Fix previews, Check in P5 (with the disk check on) a batch that has an empty file: it is under Can't be fixed, not Retry.
- A cut-short movie: one retry is offered, then it moves to Can't be fixed with both sizes.
- A normal failed file still goes through Restore, Retry and Attach.
