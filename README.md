# Migrating Google Photos to Ente Photos

Notes from a migration done in August 2026 on an Intel Mac: 8 Takeout ZIPs
(about 390 GB), about 147,000 media files. Reconstructed afterwards from logs,
file timestamps and shell history.

**It was two steps:** GooglePhotosTakeoutHelper Neo (GPTH) first, then upload of
its output with the Ente desktop app.

**Outcome:** 146,349 of the 146,370 files in GPTH's `ALL_PHOTOS` folder went
to Ente in August, in one flat album. Albums, the Archive folder, 144 ARW files
and 21 failed uploads did not. All of those were added in December, and a
second family account's photos were moved into the main account. See
[Next steps](#next-steps-cleanup-and-follow-up).

## Why GPTH, and is it needed?

A Takeout keeps most dates, locations and descriptions in a `.json` file next
to each photo, not in the photo. Album folders hold extra copies of photos, and
names get truncated. [GPTH](https://github.com/Xentraxx/GooglePhotosTakeoutHelper_Neo)
reads the JSON and writes it into the files with ExifTool, merges the album
copies, and fixes extensions. In this migration it wrote dates into 18,343
files and GPS into 56,518 (67,435 files changed in all), and cut 155,263
discovered files to 146,884. The result is a folder where each file carries its
own metadata, usable by any photo tool, not only Ente. That is the "cleaner
starting point", and many guides recommended it.

Ente doesn't need it. Its [Google Photos import guide](https://ente.com/help/photos/migration/from-google-photos/)
says the desktop app's **Upload → Google takeout** option reads the JSON
sidecars itself, stores one copy of photos that are in several albums, and makes
albums from the Takeout folders. It calls writing the JSON into the files
optional. (In September, Ente desktop 1.7.29 on this machine logged parsing
sidecars during a plain folder upload.) See also Ente's [migration FAQ](https://ente.com/help/photos/faq/migration).

Going through GPTH cost this migration its albums, the Archive folder and the
ARW files (details below). **For a library going only to Ente, use Ente's
Takeout import.** Use GPTH when you also want files with embedded metadata for
other uses, then check what the upload included.

## Scripts

They never change the photos. Each runs on the machine with the drive, or
pass an SSH host as the first argument (or `HOST=`) to run it there. Set
`DRIVE=` if the drive is not `/Volumes/ExtremeSSD`. Their output files contain
file names, so keep them private.

| Script | What it does |
| --- | --- |
| [`scripts/investigate.sh`](scripts/investigate.sh) | File counts in the GPTH output, Ente upload results per session, quick raw/MOV check by name |
| [`scripts/ente-upload-check.sh`](scripts/ente-upload-check.sh) | Reconciles `ALL_PHOTOS` with the Ente log; lists files with no upload in `~/ente-not-uploaded.txt`. `UNTIL=YYYY-MM-DD` ignores later log lines |
| [`scripts/raw-check.sh`](scripts/raw-check.sh) | Finds where Takeout raw/MOV files went in the GPTH output, by content |
| [`scripts/takeout-forensics.sh`](scripts/takeout-forensics.sh) | Collects evidence (layout, logs, tool versions, shell history) of how a migration was done |
| [`scripts/make-album-folders.sh`](scripts/make-album-folders.sh) | Makes uploadable album folders from GPTH's symlinks (APFS clones named after the `ALL_PHOTOS` files); writes only under `DEST` |

```bash
scripts/ente-upload-check.sh tb-macos-amd64-3
```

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
almost nothing, which looks like data loss but is not. `scripts/raw-check.sh`
does this matching.

**Why GPTH skipped the ARW files:** it finds media by extension, through the
Dart `mime` package plus its own list of extra extensions. In v6.2.1 that list
is `.mp`, `.mv`, `.dng`, `.cr2` and `.cover`
([`constants.dart`](https://github.com/Xentraxx/GooglePhotosTakeoutHelper_Neo/blob/v6.2.1/lib/common/constants/constants.dart)),
and `mime` does not know `.arw`, so GPTH never saw them. Its log does not
mention them. The current release, v6.4.3, has the same list, so other raw
formats such as `.NEF` are probably skipped too (not tested).

**Why the raw files were JPEGs:** likely Google's Storage saver backup
quality, which keeps a compressed copy ([Google Photos help](https://support.google.com/photos/answer/6220791)).
Not confirmed for this library. Either way, the Takeout has no raw data for
them.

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

## Next steps, cleanup and follow-up

Not all of this may be worth doing; it is the list of known gaps and loose ends.

### Upload from the account that owns the library

Ente only treats a file as "already uploaded" if the **logged-in account owns**
a file with the same name and content hash
([`upload-manager.ts`](https://github.com/ente-io/ente/blob/main/web/apps/photos/src/services/upload-manager.ts)
filters on `ownerID`; `areFilesSame` in
[`upload-service.ts`](https://github.com/ente-io/ente/blob/main/web/packages/gallery/services/upload/upload-service.ts)).
A photo you can see only because another account shared it does not count, and
uploading it again makes a new copy owned by you. Then the log says `uploaded`
rather than `addedSymlink`.

In a family plan with several Ente accounts, check which account is logged in
(Settings shows the email) before any follow-up upload. Here the main library
was uploaded from one account, and the follow-ups below from another account
that had the main album shared with it. The follow-ups worked (that account can
add to the shared album) but are owned by the second account, and a first album
test made duplicates.

### Fill the gaps in Ente

These were done on 5 December 2026 using clone copies (`cp -c`, no extra space
on APFS) in an `ente-followup` folder on the drive. They were first uploaded
from the second account, then again from the main account (see
[Moving the second account's photos](#moving-the-second-accounts-photos-into-the-main-account)):

1. **The 21 failed uploads**, listed by `scripts/ente-upload-check.sh`: all
   uploaded. The 6 motion photos went in a separate batch after restarting the
   app.
2. **The 144 ARW files** from `gpth-extraction`, copied with their JSON sidecars
   in the Takeout folder layout and uploaded with **Upload → Google takeout →
   Unzipped folder**: all uploaded, and Ente logged parsing each sidecar.
3. **`Special Folders/Archive`** (473 files, 446 photos and videos): the app
   crashed partway; uploading the folder again uploaded the rest and added the
   already-uploaded ones to the album (`addedSymlink`). `Trash` was skipped.
4. **Albums**: recreated from GPTH's album folders. See
   [How the albums were added](#how-the-albums-were-added).

### How the albums were added

GPTH's `--albums shortcut` mode makes `Albums/` and `Untitled Albums/` folders of
symlinks into `ALL_PHOTOS` (153 albums, 6,202 links here). Getting them into Ente
without uploading the photos again took four findings:

1. **Ente ignores symlinks.** Uploading a folder from `gpth-output/Albums`
   does nothing, with no message: the folder looks empty to Ente.
2. **Real files work, and cost no space as APFS clones.**
   [`scripts/make-album-folders.sh`](scripts/make-album-folders.sh) copies each
   album folder with `cp -c`, following the links.
3. **Each copy must have the name of the file in `ALL_PHOTOS`, not of the
   link.** Ente links an already-uploaded file only when name and content both
   match. When GPTH renames a file to avoid a clash (`IMG_1234(1).jpg`), the
   album link keeps the old name (`IMG_1234.jpg`); 879 of the 6,202 links here
   differ like that. A first run named the copies after the links, and Ente
   uploaded those files again. The script uses the target's name.
4. **Upload from the account that owns the photos** (see
   [above](#upload-from-the-account-that-owns-the-library)), or every photo
   uploads again.

Then:

1. Test with one album folder: **Upload → Folder**, **New album**, named after
   the folder. The log should show `addedSymlink`, not `uploaded`.
2. Upload the parent folder of all album folders: **Upload → Folder → New
   album → Separate albums**. Ente creates one album per subfolder, named after
   it, before it starts on the files, so the albums show 0 items at first.
3. If any copies uploaded as new files, Ente's **Free up space → Duplicates**
   finds them: it compares content, not names. Check one group first.

Deleting an album you don't want: choose **Keep photos**. **Delete photos**
removes those photos from every album.

Importing a new Takeout with Ente's importer is not a way to get albums onto
a GPTH-based library. **It would duplicate about 67,000 photos:** GPTH changed
those files, so they no longer match the Takeout originals, and Ente would
upload them as new files.

### Moving the second account's photos into the main account

Ente does not share face labels or person groupings between accounts, even
within a family plan, so the household now uses one account for both people.
The second account's photos had to move into the main one. Ente has no
ownership transfer, so that means export, then upload from the main account.

**Export with the CLI, not the desktop app.** The desktop app's export takes
every photo in every album the account can see, including albums shared with
it (`savedCollectionFiles` in Ente's `export.ts`, with no owner filter). Here
it offered 76,222 items, mostly the main library shared back, which would not
have fit on the drive. The
[Ente CLI](https://ente.com/help/cli/) (the new one, 0.4.7 here; the older Go
CLI is deprecated) can leave out albums owned by other accounts:

```bash
ente account login --app=photos
ente photos usage
ente photos album list
ente photos export --exclude-shared --hardlinks /Volumes/ExtremeSSD/second-account-export
```

- `ente photos usage` gives the number of files the account owns (942 here);
  `album list` has an OWNER column.
- The export had one folder per album plus `Uncategorized`, which holds the
  account's own files that sit only in someone else's album. That is how the
  follow-ups above, uploaded into the main album, were still exported.
- `--hardlinks` writes a photo once and hard-links it into its other album
  folders. Unlike symlinks, hard links are ordinary files to Ente's uploader.
- Each album folder has a `metadata/` subfolder of Ente JSON. A motion photo's
  video is named `NAME.MP.MP` next to `NAME.MP.jpg`.
- The CLI keeps its login secret in the macOS keychain, so run it in a terminal
  on the Mac itself; over SSH it fails with "User interaction is not allowed".
  `ENTE_CLI_VAULT_KEY` (from `ente vault key generate`) is the unattended
  alternative.

**Upload from the main account.** The exported album of phone photos went
into the main album with **Upload → Folder** (choose a single album if Ente
asks about the `metadata` subfolder). The follow-ups were uploaded again from
the `ente-followup` folders rather than from the export, because those kept
the original names and the Google JSON for the ARW dates. Everything uploaded
as new files (`uploaded`), as expected, since the main account did not own
them.

**Partner-shared photos are skipped by default in this case.** The 144 ARW
photos came into the main Google library through Google Photos partner
sharing, which their JSON records. Ente's **Google takeout** import skips such
photos when its **Partner shared photos** option is off (`partnerShared` in the
log, `includePartnerSharedFiles` in the code). The first try from the main
account skipped all 144 and made 4 empty albums from the Takeout's year
folders. Again with the option on and **Import to existing album**, all 144
uploaded.

**The desktop app crashed** (`render-process-gone`) twice while uploading the
473-file Archive folder, both times about 20 minutes in. Uploading the same
folder again finished it: Ente skipped what was already in the album
(`alreadyUploaded`) and uploaded the rest.

Order: upload the main account's copies first, check the log, then end the
sharing of the main album with the second account. Ending it first would take
the second account's copies out of the album before the replacements arrive.

### Check before deleting anything

- Compare Ente's count with 146,370 minus the 21 missing files.
- Spot-check dates on old photos, scans and screenshots.
- Make sure another backup exists.

### Cleanup, once checked

- `Takeout.bak`, the hand-unzipped copy, is not needed: the ZIPs are the
  originals.
- `gpth-extraction`, once the ARW files are handled, holds only JSON sidecars
  and 5 other files (2 PNG, 2 PDF, 1 without an extension). Look at those first.
- Keep the ZIPs and `gpth-output` until the Ente copy is checked.
- Keep the Google Photos library until then too.
- Delete the `ente-followup` folder and the second account's export folders
  once their uploads are checked.
- Log the CLI out on that Mac: `ente account logout`.
- The scripts leave lists in `/tmp` and `~/raw-check.txt`,
  `~/raw-check-content.txt` and `~/ente-not-uploaded.txt`.

### Upstream

- GPTH Neo skips `.arw` silently (see above). Not reported yet; an issue at
  <https://github.com/Xentraxx/GooglePhotosTakeoutHelper_Neo/issues> would help
  the next person.

## Worth trying next time

Skip GPTH and use the Ente desktop app's **Google takeout** import on the
unzipped Takeout (see [Why GPTH](#why-gpth-and-is-it-needed)). Test it on a
small export first and compare dates, albums, motion photos and raw files.
