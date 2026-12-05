# Migrating Google Photos to Ente Photos

Notes from a migration done in August 2026 on an Intel Mac: 8 Takeout ZIPs
(about 390 GB), about 147,000 media files. Reconstructed afterwards from logs,
file timestamps and shell history.

**It was two steps:** GooglePhotosTakeoutHelper Neo (GPTH) first, then upload of
its output with the Ente desktop app.

## Before you start

- An external drive. The ZIPs (~390 GB) plus GPTH output (~370 GB) came to
  about 760 GB, so allow more than that.
- Keep the original ZIPs. GPTH moves files out of its input folder.

## 1. Export from Google

Use <https://takeout.google.com>, select only Google Photos, choose 50 GB ZIPs,
and download every part to the external drive.

## 2. Install tools

```bash
brew install exiftool sevenzip
cd ~/Downloads
curl -LO https://github.com/Xentraxx/GooglePhotosTakeoutHelper_Neo/releases/download/v6.2.1/gpth_neo-6.2.1-release-macos-x64.bin
chmod +x gpth_neo-6.2.1-release-macos-x64.bin
```

## 3. Process with GPTH

Run it with no arguments for interactive mode:

```bash
./gpth_neo-6.2.1-release-macos-x64.bin
```

The log records these equivalent options (the ZIPs were extracted first, to
`gpth-extraction`):

```bash
./gpth_neo-6.2.1-release-macos-x64.bin \
  --input "/Volumes/ExtremeSSD/gpth-extraction/Takeout/Google Photos" \
  --output /Volumes/ExtremeSSD/gpth-output \
  --albums shortcut --divide-to-dates 0 --fix-extensions standard
```

That run took 1h 38m. It writes a log and `progress.json` to the output folder.

## 4. Check what GPTH left behind

Anything other than JSON still in the input folder was not moved to the output:

```bash
find /Volumes/ExtremeSSD/gpth-extraction -type f ! -iname '*.json'
```

In this migration that included 144 Sony `.ARW` files, and the output had no
`.ARW` files. Check raw formats and videos before deleting anything.

### Raw files and MOVs: renamed, except ARW

Most "raw" files in the Takeout were JPEG data under a raw extension (`file`
reports `JPEG image data`); only one `.DNG` was a real raw (TIFF-based) file.
GPTH's `--fix-extensions standard` renamed the JPEG ones to `.jpg`, and some
QuickTime files to `.mp4`. Matching by content (last 64 KiB, or pixel
dimensions for small files whose header GPTH rewrote) gave:

| Type | In Takeout | In `gpth-output` |
| --- | --- | --- |
| `.ARW` | 144 | **None.** All 144 are still in `gpth-extraction`, identical to the Takeout copies |
| `.CR2` | 44 | All 44, as `.jpg` (25 under the same name, 19 under another) |
| `.DNG` | 535 | All: 534 as `.jpg` (22 under another name), the real one as `.dng` |
| `.MOV` | 183 (190 with duplicates) | All: 180 as `.mp4`, 3 as `.mov` |

So the ARW files are missing from the output and from Ente; the rest are
there under new extensions. Searching the output for `.cr2` or `.dng` finds
almost nothing, which looks like data loss but is not.

## 5. Upload with Ente

Install the Ente desktop app and upload from `gpth-output`. The upload is long;
the app's log is `~/Library/Logs/ente/ente.log`.

### What was uploaded: `ALL_PHOTOS` only, into one album

Ente desktop 1.7.27 queued 146,370 files, exactly the number of files in
`gpth-output/ALL_PHOTOS`, and put them all in a single Ente album. It took four
sessions (the app resumes the pending queue after a restart). Every file name in
the log's upload results is in `ALL_PHOTOS`.

So Ente was never given:

- **Albums.** With `--albums shortcut`, GPTH makes `Albums/` (147 folders,
  5,677 symlinks) and `Untitled Albums/` (6 folders, 525 symlinks) that link into
  `ALL_PHOTOS`. Nothing in them was uploaded, so the album structure is not in
  Ente.
- **`Special Folders/`**: 473 files in `Archive` and 41 in `Trash`. These are
  not copies of `ALL_PHOTOS` files: 431 of the names are absent from
  `ALL_PHOTOS`, and the 86 same-named files there differ in size.

### Did the uploads succeed?

Almost all of them:

| Result | Files |
| --- | --- |
| Uploaded | 141,047 |
| Video half of a motion photo, uploaded with its image as one live photo | 5,302 |
| Failed, never retried | 15 |
| Video half of a failed motion photo | 6 |
| **Total** | **146,370** |

The 15 failures were 6 Pixel motion photos (`Array buffer allocation failed`,
the app running out of memory), 7 JPEGs (`Failed to fetch`, network errors), and
2 large MP4s (192 MB and 1.9 GB). One failure among the 15 was an HTTP 500
from `/multipart-upload`. A failed file is not put back in the pending queue: the
last session ended with an empty queue, and the next start resumed nothing. So
21 files from `ALL_PHOTOS` (the 15 plus 6 motion-photo videos) are not in Ente.

To list failures and reconcile counts from the log:

```bash
L=~/Library/Logs/ente/ente.log
grep -E 'Uploading [0-9]+ files|Resuming pending' "$L"
grep -o '\] Upload .* | [A-Za-z]*' "$L" | sed 's/.*| //' | sort | uniq -c
grep 'Upload .* | failed' "$L"
grep 'Upload failed for' "$L"
```

A motion photo's video (`.MP` or `.mp4` with the same name as its image) gets
no log line of its own, so count those separately before deciding files are
missing.

## Not needed next time

- Unzipping the ZIPs by hand (this was done, then set aside as `Takeout.bak`;
  GPTH used its own extraction).

## Still to do from this migration

- Upload the 144 ARW files left in `gpth-extraction`.
- Upload `Special Folders/Archive` (and `Trash`, if wanted).
- Retry the 21 files that failed to upload.
- Recreate albums in Ente if they matter: the upload was one flat album.

## Worth trying next time

Not done in this migration: the Ente desktop app can import Takeout ZIPs
directly (<https://ente.com/help/photos/migration/from-google-photos/>). Test it
on a small export first and compare dates, albums and raw files.
