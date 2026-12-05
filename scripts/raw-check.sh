#!/bin/bash
# Find where raw and MOV files from an unzipped Takeout ended up in the GPTH
# output, by content rather than name: GPTH renames extensions and rewrites
# headers (dates, GPS), so names and sizes change. Two files match when their
# last 64 KiB (half the file, for small files) are identical and sizes are
# within 2%. Also reports files still sitting in GPTH's input folder.
# Reads only; writes details to ~/raw-check-content.txt (file names: keep private).
# Usage: [DRIVE=...] [SRC=Takeout.bak] [OUT=gpth-output] [LEFT=gpth-extraction]
#        [EXTS="arw dng cr2 mov"] scripts/raw-check.sh [ssh-host]

HOST="${1:-${HOST:-}}"
DRIVE="${DRIVE:-/Volumes/ExtremeSSD}"
SRC="${SRC:-Takeout.bak}"; OUT="${OUT:-gpth-output}"; LEFT="${LEFT:-gpth-extraction}"
EXTS="${EXTS:-arw dng cr2 mov}"
if [ -n "$HOST" ] && [ -z "${ON_REMOTE:-}" ]; then
  exec ssh "$HOST" "ON_REMOTE=1 DRIVE='$DRIVE' SRC='$SRC' OUT='$OUT' LEFT='$LEFT' EXTS='$EXTS' bash -s" < "$0"
fi

cd "$DRIVE" || exit 1
find "$SRC" -type f ! -name '._*' > /tmp/rc-src.lst
find "$OUT" -type f ! -name '._*' ! -name .DS_Store > /tmp/rc-out.lst
find "$LEFT" -type f ! -name '._*' ! -iname '*.json' 2>/dev/null > /tmp/rc-left.lst

EXTS="$EXTS" perl -MDigest::SHA=sha1_hex -e '
  use strict; use warnings;
  my %want = map { lc($_) => 1 } split " ", $ENV{EXTS};
  sub ext  { my ($n) = $_[0] =~ m{\.([^./]+)$}; return lc($n // "") }
  sub base { my $b = $_[0]; $b =~ s{.*/}{}; return $b }
  sub stem { my $s = lc base($_[0]); $s =~ s/\.[^.]*$//; return $s }
  sub tailn { my ($s) = @_; return $s >= 131072 ? 65536 : int($s / 2) }
  sub th { my ($f, $n) = @_; open(my $h, "<", $f) or return ""; binmode $h;
           my $s = -s $h; seek($h, $s - $n, 0); read($h, my $d, $n); close $h; return sha1_hex($d) }
  sub kind { my ($f) = @_; open(my $h, "<", $f) or return "?"; binmode $h; read($h, my $b, 12); close $h;
             return "JPEG" if $b =~ /^\xFF\xD8/; return "TIFF/raw" if $b =~ /^(II\*\0|MM\0\*)/;
             return "QuickTime/MP4" if substr($b, 4, 4) =~ /^(ftyp|moov|mdat|wide|free)$/; return "other" }
  sub lines { open(my $h, "<", $_[0]) or die "$_[0]: $!"; chomp(my @l = <$h>); return @l }

  my (@orig, %seen);
  for my $p (lines("/tmp/rc-src.lst")) {
    next unless $want{ext($p)};
    my $s = -s $p; next if $seen{base($p) . "/" . $s}++;
    push @orig, { p => $p, s => $s, n => tailn($s), kind => kind($p) };
  }
  $_->{h} = th($_->{p}, $_->{n}) for @orig;
  @orig = sort { $a->{s} <=> $b->{s} } @orig;
  my %left = map { base($_) . "/" . (-s $_) => 1 } lines("/tmp/rc-left.lst");
  my %outstem; $outstem{stem($_)} = 1 for lines("/tmp/rc-out.lst");

  for my $f (lines("/tmp/rc-out.lst")) {
    my $z = -s $f; my %cache;
    my ($lo, $hi) = (0, scalar @orig);   # first original with size >= z/1.02
    while ($lo < $hi) { my $m = int(($lo + $hi) / 2); if ($orig[$m]{s} < $z / 1.02) { $lo = $m + 1 } else { $hi = $m } }
    for (my $i = $lo; $i < @orig && $orig[$i]{s} <= $z / 0.98; $i++) {
      my $o = $orig[$i]; next if $o->{found} || $o->{n} > $z;
      my $h = $cache{$o->{n}} //= th($f, $o->{n});
      next unless $h eq $o->{h};
      $o->{found} = "found as ." . ext($f) . (stem($f) eq stem($o->{p}) ? " (same name)" : " (other name)");
    }
  }

  my (%count, @detail);
  for my $o (@orig) {
    my $r = $o->{found}
         // ($left{base($o->{p}) . "/" . $o->{s}} ? "NOT in output; still in input folder"
         :  $outstem{stem($o->{p})}               ? "not matched by content; same-name file exists, check by hand"
         :                                          "NOT in output");
    $count{ext($o->{p}) . "\t" . $o->{kind} . "\t" . $r}++;
    push @detail, join("\t", ext($o->{p}), $o->{kind}, $r, $o->{p});
  }
  print "count\text\tcontent\tresult\n";
  printf "%5d\t%s\n", $count{$_}, $_ for sort keys %count;
  open(my $d, ">", "$ENV{HOME}/raw-check-content.txt") or die; print $d "$_\n" for sort @detail; close $d;
  print "Details: $ENV{HOME}/raw-check-content.txt\n";
'
