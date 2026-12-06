#!/bin/bash
# Turn GPTH's symlinked album folders into folders of real files that Ente can
# upload: Ente ignores symlinks. Each copy is an APFS clone (cp -c, no extra
# space) named after the file in ALL_PHOTOS, not after the link, because Ente
# only links an already-uploaded file when both name and content match.
# Reads gpth-output; writes only under DEST.
# Usage: [DRIVE=...] [DEST=ente-followup/albums] scripts/make-album-folders.sh [ssh-host]
#        Then upload DEST with Upload -> Folder -> New album -> Separate albums,
#        logged in as the account that owns the photos.

HOST="${1:-${HOST:-}}"
DRIVE="${DRIVE:-/Volumes/ExtremeSSD}"
DEST="${DEST:-ente-followup/albums}"
if [ -n "$HOST" ] && [ -z "${ON_REMOTE:-}" ]; then
  exec ssh "$HOST" "ON_REMOTE=1 DRIVE='$DRIVE' DEST='$DEST' bash -s" < "$0"
fi

cd "$DRIVE" || exit 1
G=gpth-output
[ -e "$DEST" ] && { echo "$DEST exists; pick a new DEST" >&2; exit 1; }
for top in Albums "Untitled Albums"; do
  for d in "$G/$top"/*/; do
    a=$(basename "$d")
    [ -e "$DEST/$a" ] && { echo "skipped, name used twice: $top/$a" >&2; continue; }
    mkdir -p "$DEST/$a"
    find "$d" -maxdepth 1 -type l | while IFS= read -r l; do
      t=$(readlink "$l")
      case "$t" in /*) ;; *) t="${l%/*}/$t" ;; esac
      cp -cp "$t" "$DEST/$a/${t##*/}"
    done
  done
done
echo "albums: $(find "$DEST" -mindepth 1 -maxdepth 1 -type d | wc -l)  files: $(find "$DEST" -type f | wc -l)  symlinks left: $(find "$DEST" -type l | wc -l)"
