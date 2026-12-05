#!/bin/bash
# Collect evidence of how a Google Takeout -> Ente migration was done.
# Reads only; writes one report file in $HOME. Works with macOS bash 3.2.
# Usage: [HOST=<ssh-host>] scripts/takeout-forensics.sh [/path/to/drive]
#        The report stays on the machine it ran on.
# REVIEW THE REPORT before sharing: it can contain file names, album names,
# email addresses, or secrets typed on a command line.

DRIVE="${1:-${DRIVE:-}}"
if [ -n "${HOST:-}" ] && [ -z "${ON_REMOTE:-}" ]; then
  exec ssh "$HOST" "ON_REMOTE=1 DRIVE='$DRIVE' bash -s" < "$0"
fi
OUT="$HOME/takeout-forensics-$(hostname -s)-$(date +%Y%m%d-%H%M).txt"
PAT='gpth|takeout|(^|[^a-z])ente([^a-z]|$)|exiftool|unzip|7zz?[[:space:]]|ditto|rclone'

sec() { printf '\n===== %s =====\n' "$*"; }
info() {  # created | modified | bytes | name
  if [ "$(uname)" = Darwin ]; then
    stat -f '%SB | %Sm | %z | %N' -t '%Y-%m-%d %H:%M' "$@"
  else
    stat -c '%w | %y | %s | %n' "$@"
  fi
}
peek() { sec "FILE $1"; info "$1"; head -n 25 "$1" | cut -c1-300; echo '  [...]'; tail -n 25 "$1" | cut -c1-300; }

report() {
  sec HOST; hostname; uname -a; date

  if [ -n "$DRIVE" ] && cd "$DRIVE"; then
    sec "TOP LEVEL (created | modified | bytes | name)"
    info * .[!.]* 2>/dev/null

    for d in */; do
      d="${d%/}"
      sec "DIR $d"
      du -sh "$d" 2>/dev/null
      echo "files: $(find "$d" -type f ! -name '._*' | wc -l)  symlinks: $(find "$d" -type l | wc -l)"
      echo "-- layout (depth 3, first 60)"
      find "$d" -maxdepth 3 -type d | head -n 60
      echo "-- extensions"
      find "$d" -type f ! -name '._*' | sed -n 's/.*\.\([^./]*\)$/\1/p' |
        tr '[:upper:]' '[:lower:]' | sort | uniq -c | sort -rn | head -n 15
    done

    sec "LOG AND STATE FILES"
    find . -maxdepth 4 -type f ! -name '._*' \
      \( -name '*.log' -o -name 'progress.json' -o -name 'albums-info.json' \
         -o -name '*gpth*.txt' -o -name '*.sh' -o -name '*.md' \) |
      head -n 40 | while IFS= read -r f; do peek "$f"; done
  fi

  sec "TOOLS"
  for t in gpth gpth-macos gpth-neo exiftool 7z 7zz ente rclone; do
    command -v "$t"
  done
  command -v brew >/dev/null && brew list --versions exiftool sevenzip p7zip ente ente-cli 2>/dev/null
  ls -ld /Applications/ente*.app /Applications/Ente*.app 2>/dev/null
  find "$HOME" ${DRIVE:+"$PWD"} -maxdepth 3 -type f -iname 'gpth*' 2>/dev/null |
    while IFS= read -r f; do
      info "$f"
      command -v mdls >/dev/null && mdls -name kMDItemWhereFroms "$f"
    done

  sec "SHELL HISTORY MATCHES"
  for h in "$HOME"/.zsh_history "$HOME"/.bash_history "$HOME"/.zsh_sessions/*.history \
           "$HOME"/.local/share/fish/fish_history; do
    [ -f "$h" ] || continue
    echo "--- $h"; info "$h"
    LC_ALL=C grep -a -n -i -E "$PAT" "$h" | tail -n 200 | cut -c1-400
  done

  sec "ENTE LOGS"
  for f in "$HOME"/Library/Logs/ente/*.log "$HOME"/.config/ente/logs/*.log; do
    [ -f "$f" ] || continue
    echo "--- $f"; info "$f"
    LC_ALL=C grep -a -i -E 'takeout|\.zip|gpth|uploading [0-9]|upload (started|completed|done)|export' "$f" |
      head -n 80 | cut -c1-300
  done
  echo "--- ente config dirs (names only)"
  ls -ld "$HOME/.ente" "$HOME/Library/Application Support/ente" 2>/dev/null

  sec "CLAUDE CODE SESSIONS MENTIONING THIS (paths only)"
  grep -r -l -i -E 'gpth|google takeout' "$HOME/.claude/projects" 2>/dev/null | head -n 20
}

report > "$OUT" 2>&1
echo "Report written to $OUT"
