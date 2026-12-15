#!/bin/bash
set -eu
source_png="$(dirname "$0")/../assets/StudyGate.png"
icons=$(mktemp -d)
trap 'rm -rf "$icons"' EXIT
setdir="$icons/StudyGate.iconset"
mkdir "$setdir"
for n in 16 32 128 256 512; do
  file="$setdir/icon_${n}x${n}"
  sips -z "$n" "$n" "$source_png" --out "$file.png" >/dev/null
  double=$((n * 2))
  sips -z "$double" "$double" "$source_png" --out "$file@2x.png" >/dev/null
done
# Pack the ten PNG representations as big-endian ICNS chunks.
perl -e '
  use strict;
  my $dir = shift;
  my @types = qw(icp4 ic11 icp5 ic12 ic07 ic13 ic08 ic14 ic09 ic10);
  my $body = "";
  for my $n (16,32,128,256,512) {
    for my $suffix ("", "\@2x") {
      open my $png, "<:raw", "$dir/icon_${n}x$n$suffix.png" or die $!;
      local $/;
      my $data = <$png>;
      $body .= pack("a4N", shift @types, length($data)+8) . $data;
    }
  }
  print pack("a4N", "icns", length($body)+8), $body;
' "$setdir" > "$1"
