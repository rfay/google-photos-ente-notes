#!/bin/bash
# Reconcile gpth-output/ALL_PHOTOS with the Ente desktop log: which files
# uploaded, which failed, and which never had an upload result. Pixel
# motion-photo videos (.MP/.mp4 next to an image of the same name) are uploaded
# with their image and get no log line, so they are paired, not counted missing.
# Reads only; writes lists in /tmp and ~/ente-not-uploaded.txt (file names: keep private).
# Usage: [DRIVE=...] [UNTIL=2026-09-15] scripts/ente-upload-check.sh [ssh-host]
#        UNTIL ignores log lines from that date on (e.g. a later, different account).

HOST="${1:-${HOST:-}}"
DRIVE="${DRIVE:-/Volumes/ExtremeSSD}"
UNTIL="${UNTIL:-9999}"
if [ -n "$HOST" ] && [ -z "${ON_REMOTE:-}" ]; then
  exec ssh "$HOST" "ON_REMOTE=1 DRIVE='$DRIVE' UNTIL='$UNTIL' bash -s" < "$0"
fi

L="$HOME/Library/Logs/ente/ente.log"
cd "$DRIVE/gpth-output/ALL_PHOTOS" || exit 1
export LC_ALL=C

grep '\[info\] Upload .* | ' "$L" | awk -v u="[$UNTIL" '$1 < u' |
  sed -E 's/^\[[^]]*\] \[rndr\] \[info\] Upload (.*) \| ([A-Za-z]+).*/\2	\1/' > /tmp/ente-res.tsv
find . -type f ! -name '._*' ! -name .DS_Store | sed 's#.*/##' | sort -u > /tmp/allp.lst
awk -F'\t' '$1 ~ /^uploaded/ {print $2}' /tmp/ente-res.tsv | sort -u > /tmp/ok.lst
awk -F'\t' '$1 == "start"    {print $2}' /tmp/ente-res.tsv | sort -u > /tmp/started.lst
awk -F'\t' '$1 == "failed"   {print $2}' /tmp/ente-res.tsv | sort -u | comm -23 - /tmp/ok.lst > /tmp/failed.lst
comm -23 /tmp/allp.lst /tmp/started.lst > /tmp/notstarted.lst

# A never-started file is a motion-photo video when an uploaded image shares its stem.
awk 'function st(s){ sub(/\.[^.]*$/, "", s); return tolower(s) }
  NR==FNR { s=st($0); ok[s]=1; ok[st(s)]=1; next }
  { if (st($0) in ok) p++; else print }
  END { print p+0 > "/tmp/paired.count" }' /tmp/ok.lst /tmp/notstarted.lst > /tmp/unpaired.lst

echo "Ente sessions:"; grep -E 'Uploading [0-9]+ files|Resuming pending' "$L" | awk -v u="[$UNTIL" '$1 < u' | cut -c1-120 | sed -E 's/collection .*/collection <name>/'
echo "Results:"; cut -f1 /tmp/ente-res.tsv | sort | uniq -c
echo "ALL_PHOTOS files:                      $(wc -l < /tmp/allp.lst)"
echo "uploaded:                              $(wc -l < /tmp/ok.lst)"
echo "motion-photo videos paired with image: $(cat /tmp/paired.count)"
echo "failed, never uploaded later:          $(wc -l < /tmp/failed.lst)"
echo "no result, not paired:                 $(wc -l < /tmp/unpaired.lst)"
echo "uploaded names not in ALL_PHOTOS:      $(comm -13 /tmp/allp.lst /tmp/ok.lst | wc -l)"
echo "Failure reasons:"; grep 'Upload failed for' "$L" | sed -E 's/.*Upload failed for [^:]*: //' | cut -c1-60 | sort | uniq -c

out="$HOME/ente-not-uploaded.txt"
{ echo "# ALL_PHOTOS files with no successful Ente upload: size<TAB>reason<TAB>path"
  while read -r f; do
    r=$(grep -F "Upload failed for $f:" "$L" | tail -1 | sed -E 's/.*Upload failed for [^:]*: //' | cut -c1-40)
    echo "$(stat -f %z "$f")	failed: ${r:-see log}	ALL_PHOTOS/$f"
  done < /tmp/failed.lst
  while read -r f; do echo "$(stat -f %z "$f")	no upload result	ALL_PHOTOS/$f"; done < /tmp/unpaired.lst
} > "$out"
echo "List: $out ($(grep -vc '^#' "$out") files)"
