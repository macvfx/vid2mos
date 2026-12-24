# P5 Preview Monitor 0.4.0 (build 60)

Fix previews can now generate previews and extract metadata on the same client and SSH account, then review and apply both together. Source remains private; this repository distributes the signed and notarized macOS app. Requires macOS 14 or later.

- Add already archived files with a file/folder picker or drag/drop, even when the archive plan generated no preview. Check in P5 before generation.
- Configure the Metadata tab, then Retry. The generation popup explains metadata participation. After generation, choose **Review previews + metadata…** and review the JPEG plus actual values before **Apply**.
- **Read and compare metadata** reads source files and P5 without changing either. ffprobe and optional ExifTool run directly on the selected extraction machine/account, locally or over SSH; no mdscraper installation is required.
- Metadata Tools detects tools and versions, saves choices per machine/account and shows visible ExifTool enable/check/install guidance. Successful tool results remain available when another tool fails.
- Existing previews and populated metadata are preserved by default. Replacement is explicit; CopyTrust's CT_XXH64 remains protected. Other text fields are configurable, and CT_TOOL records the sending app/version when other metadata changes. Original archive paths stay separate from restored read paths.
- Reviewed updates retain private intent/readback receipts. Uncertain combined outcomes offer read-only verification and block another apply for that entry; requests are never automatically replayed. Pause other writers for the selected entries while reviewing/applying.

Operator testing confirmed combined updates and retrieval in P5 Archive Search for tested entries. A reported P5 web GUI display issue remains undiagnosed. Broader server/file combinations, explicit preview replacement, restart recovery and the oldest supported macOS remain acceptance work; metadata screening is not archive/content verification or permission to delete source files.

Version 0.4.0 has been replaced by 0.4.1. Download the DMG and SHA-256 file from [the 0.4.1 release](https://github.com/macvfx/vid2mos/releases/tag/v0.4.1%2B62). Install by dragging the app to Applications. Keep your existing settings and SSH setup; check the extraction client's tools before your first metadata run.
