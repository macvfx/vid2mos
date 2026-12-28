# vid2mos

Makes one JPEG preview of a video: a 4 x 3 grid of 12 frames sampled across it. Use it from a shell,
or as the preview (thumbnail) script in **Archiware P5**.

The main script is **`vid2mos-hardened.sh`**, a hardened rewrite of the `vid2mos.sh` in Archiware's
blog post
[Generate mosaic-style video previews in P5 Archive](https://www.archiware.com/blog/generate-mosaic-style-video-previews-in-p5-archive/).
The idea and the output format come from that post. The other tools here help you install it, choose
what to use it on, and find out why a preview failed.

## Start here: `vid2mos-hardened.sh`

Use it instead of the original because:

- **Short clips work.** The original made no preview for most clips under about 10 seconds, and
  reported success anyway.
- **Every run is logged**, with the machine, the file and the reason for any failure.
- **Nothing hangs.** Slow or offline files are stopped, with a time limit that grows with the file.
- **More formats work.** A codec P5's ffmpeg cannot read is tried again with a second ffmpeg, if one
  is installed.

Try it on one file (needs `ffmpeg` and `ffprobe`; P5's own are used by default):

```bash
./vid2mos-hardened.sh --test -v /path/to/video.mov
```

Install it for P5, on **every** machine that may make previews:

```bash
sudo ./prepare-client.sh
```

Where the clients are managed with Munki or a similar tool, `./build-pkgs.sh` makes a package that
installs the script to the same path, for every client at once, and a second one with the testing
tools; see the [full guide](VID2MOS-HARDENED-README.md#as-a-package-with-munki-or-another-mac-management-tool).

Then set P5's preview script to `/Library/Scripts/vid2mos-hardened.sh`. Settings, manual install and
test results are in the [full guide](VID2MOS-HARDENED-README.md).

## Which tool do I need?

| I want to... | Use | Guide |
|---|---|---|
| Make previews | **`vid2mos-hardened.sh`** | [Full guide](VID2MOS-HARDENED-README.md) |
| Get a Mac ready, or check that it is | `prepare-client.sh` | [Use with P5](VID2MOS-HARDENED-README.md#use-with-archiware-p5) |
| Install the script (and the tools) on many Macs with Munki | `build-pkgs.sh` | [As a package](VID2MOS-HARDENED-README.md#as-a-package-with-munki-or-another-mac-management-tool) |
| See which runs failed or never finished, on which machine | `vid2mos-log-summary.sh` | [Use with P5](VID2MOS-HARDENED-README.md#use-with-archiware-p5) |
| Know which file types are on my storage, and which can have previews | `type-survey.sh` | [Type survey](TYPE-SURVEY-README.md) |
| Know how many files are too big for the time limit | `size-survey.sh` | [Sizing and retrying](RETRY-AND-SIZE-README.md) |
| Retry failed files, with more time or another ffmpeg | `vid2mos-test-runner.sh` | [Sizing and retrying](RETRY-AND-SIZE-README.md) |
| Try previews on a whole folder | `batch-vid2mos.sh` | [Sizing and retrying](RETRY-AND-SIZE-README.md) |
| Find out what is wrong with a list of movies | `inspect-movies.sh` | [Inspect movies](INSPECT-MOVIES-README.md) |
| Tell whether one video is real and complete | Commands already on a Mac, plus ffmpeg | [Checking video files](CHECKING-VIDEO-FILES.md) |
| Test the scripts on my own machine | `test-vid2mos.sh` | [Testing](TESTING.md) |

Changes are listed in the [changelog](CHANGELOG.md).

## Metadata as well: mdscraper

P5 can run two scripts on each file it archives. This one makes the **preview**. For the **metadata** (size, codec, frame rate, timecode, date
and so on, as searchable index fields), see [mdscraper](https://github.com/macvfx/mdscraper), in place of the sample `exiftool.sh`.

## CopyTrust and P5 previews

[CopyTrust](https://github.com/macvfx/MHL#copytrust) is a macOS app for copying and verifying camera cards and folders, with MHL hash
lists and optional Archiware P5 archiving. Its public documentation and releases are in the MHL repository.

CopyTrust generates its own media metadata and, when enabled, previews for P5. It also adds `CT_*` (CopyTrust) archive index fields,
including media properties such as `CT_FRAME` and `CT_CODEC`, plus copy-verification details such as `CT_ASSET`, `CT_XXH64`, `CT_STATE`
and `CT_CARD`.

For archives submitted by CopyTrust, use a P5 plan without its own preview or metadata scripts. A plan that runs vid2mos can replace
CopyTrust's previews. Use vid2mos and mdscraper for files archived through other workflows; mdscraper's `--map copytrust` option writes
media properties into the same index fields without recreating CopyTrust's verification evidence.
See the [CopyTrust User Guide](https://github.com/macvfx/MHL/blob/main/copytrust/CopyTrust_UserGuide.md) for P5 setup and field definitions.

## P5 Preview Monitor (Mac desktop app)

A macOS app that watches preview generation on the P5 server and every client by reading
`vid2mos-hardened.sh`'s logs, and repairs failed previews: it finds each file in P5, restores it if the source is
gone, makes the preview again on a client and attaches it to the archive entry. Its releases are
published here; see [0.4.3](p5-preview-monitor/RELEASE-NOTES-0.4.3.md) (latest), [0.4.2](p5-preview-monitor/RELEASE-NOTES-0.4.2.md), [0.4.1](p5-preview-monitor/RELEASE-NOTES-0.4.1.md), [0.4.0](p5-preview-monitor/RELEASE-NOTES-0.4.0.md), [0.3.10](p5-preview-monitor/RELEASE-NOTES-0.3.10.md),
[0.3.8](p5-preview-monitor/RELEASE-NOTES-0.3.8.md), [0.3.7](p5-preview-monitor/RELEASE-NOTES-0.3.7.md), [0.3.6](p5-preview-monitor/RELEASE-NOTES-0.3.6.md), [0.3.5](p5-preview-monitor/RELEASE-NOTES-0.3.5.md), [0.3.4](p5-preview-monitor/RELEASE-NOTES-0.3.4.md), [0.3.2](p5-preview-monitor/RELEASE-NOTES-0.3.2.md), [0.3.1](p5-preview-monitor/RELEASE-NOTES-0.3.1.md) and
[0.3.0](p5-preview-monitor/RELEASE-NOTES-0.3.0.md). Since 0.3.4 it also shows each machine's script and ffmpeg versions and
can copy the latest `vid2mos-hardened.sh` to a machine for you to install. Since 0.3.5 its diagnostics can be
sanitized for sharing, it follows several P5 jobs at once, and a retry can be copied as a Terminal command with no time limit. Since 0.3.6 **Inspect…** asks a machine why a
file gets no preview (missing, a link, empty, unreadable, or a video track tag ffmpeg does not know). Since 0.3.7 a JPEG you made by hand,
for a file too large for a retry, can be attached like a retry's preview. Since 0.3.8 a Needs attention line can be
dismissed once noted, and the versions check also reads `/Library/Scripts/mdscraper.sh`. Since 0.3.10 the
Versions card offers **Fix…** for an out-of-date mdscraper, and for ffmpeg by copying an installer package you choose. Since 0.4.1 each JPEG is fully
decoded before it goes to P5, and Diagnostics lists each request made to P5. Since 0.4.2, previews made from ProRes and other 4:2:2 or 4:4:4 video are accepted; 0.4.1 refused them.

## Credit and licence

The work here is under the [MIT licence](LICENSE). `vid2mos-hardened.sh` is derived from the `vid2mos.sh` script in Archiware's blog post
linked above; what it keeps of that script is Archiware's and is not relicensed here. P5 Preview Monitor is a separate app and is not under this licence. Archiware P5 is a
product of Archiware GmbH; this project is independent and not affiliated with or supported by
Archiware. Provided as is, without warranty: test it on copies before relying on it.

Preview Monitor 0.4.0 adds same-client/account ffprobe and optional ExifTool extraction, Metadata Tools detection and one reviewed preview/metadata Apply in Fix previews. Existing values/previews stay unless replacement is explicit; CopyTrust hashes remain protected. See the [0.4.0 notes](p5-preview-monitor/RELEASE-NOTES-0.4.0.md) for workflow and acceptance limits.
