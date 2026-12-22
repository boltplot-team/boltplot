#!/bin/bash
# Records the animations and images of the README into screenshots/.
# Usage: tool/record.sh [scene ...]    Needs ffmpeg.
set -e
cd "$(dirname "$0")/.."
export OUT="$PWD/build/media"
export FLUTTER_ROOT="${FLUTTER_ROOT:-$(dirname "$(dirname "$(readlink -f "$(which flutter)")")")}"
mkdir -p "$OUT" screenshots

scenes=("$@")
if [ ${#scenes[@]} -eq 0 ]; then
  scenes=(hero line bars ranking s_curve donut gauge sparkline million themes benchmark)
fi
flutter test tool/media_test.dart --name "^($(IFS='|'; echo "${scenes[*]}"))$"

for name in "${scenes[@]}"; do
  if [ -f "$OUT/$name.png" ]; then
    cp "$OUT/$name.png" "screenshots/$name.png"
    continue
  fi
  # Scrolling changes every pixel, so these get fewer colors.
  case $name in million | ranking) colors=40 ;; *) colors=128 ;; esac
  ffmpeg -y -loglevel error -i "$OUT/$name.mkv" -filter_complex \
    "split[a][b];[a]palettegen=max_colors=$colors:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
    -loop 0 "screenshots/$name.gif"
done
ls -la screenshots
