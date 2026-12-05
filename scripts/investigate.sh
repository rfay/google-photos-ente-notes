#!/bin/bash
# Overview of a GPTH + Ente migration: file counts in the GPTH output, Ente
# upload results per session, and a first pass over raw/MOV files.
# Reads the drive and the Ente log; writes temp lists in /tmp and ~/raw-check.txt.
# Usage: [DRIVE=/Volumes/ExtremeSSD] scripts/investigate.sh [ssh-host]
#        (or HOST=<ssh-host>); with no host it runs on this machine.

HOST="${1:-${HOST:-}}"
DRIVE="${DRIVE:-/Volumes/ExtremeSSD}"
if [ -n "$HOST" ] && [ -z "${ON_REMOTE:-}" ]; then
  exec ssh "$HOST" "ON_REMOTE=1 DRIVE='$DRIVE' bash -s" < "$0"
fi

cd "$DRIVE" || exit 1
echo "== file counts"
for d in gpth-output gpth-output/ALL_PHOTOS "gpth-output/Special Folders" "gpth-output/Untitled Albums" gpth-output/Albums; do
  echo "$d: files=$(find "$d" -type f ! -name '._*' ! -name .DS_Store | wc -l) links=$(find "$d" -type l | wc -l)"
done
echo "== Ente upload results per run"
LC_ALL=C awk '
  /Uploading [0-9]+ files/ { run=$0; sub(/\].*/, "", run); sub(/^\[/, "", run); print "run " run ": " $(NF-1) " files"; next }
  /\[info\] Upload .* \| / { s=$0; sub(/.*\| */, "", s); split(s, w, " "); if (run!="") n[run " " w[1]]++ }
  END { for (k in n) print k, n[k] }
' "$HOME/Library/Logs/ente/ente.log" | sort
echo "== raw and MOV check (by name and size only; see raw-check.sh for content matching)"
list() { find "$@" -type f ! -name '._*' -exec stat -f '%z/%N' {} +; }
list gpth-output > /tmp/out.lst
list Takeout.bak \( -iname '*.arw' -o -iname '*.dng' -o -iname '*.cr2' -o -iname '*.mov' \) > /tmp/raw.lst
awk -F/ '
  function stem(n) { sub(/\.[^.]*$/, "", n); return tolower(n) }
  function ext(n)  { sub(/.*\./, "", n); return tolower(n) }
  NR==FNR { k=stem($NF); sizes[k]=sizes[k] " " $1; next }
  { n=$NF; if (seen[n, $1]++) next
    k=stem(n); r="no-same-name"
    if (k in sizes) { r="different-size-only"
      c=split(sizes[k], s, " ")
      for (i=1;i<=c;i++) if (s[i] >= $1*0.98 && s[i] <= $1*1.02) r="similar-size" }
    print ext(n) "\t" r "\t" n }
' /tmp/out.lst /tmp/raw.lst > "$HOME/raw-check.txt"
cut -f1,2 "$HOME/raw-check.txt" | sort | uniq -c
echo "Details: $HOME/raw-check.txt"
