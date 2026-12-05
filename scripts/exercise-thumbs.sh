#!/bin/zsh
# Renders each exercise motion's still with the app's own 3D mannequin and writes it to
# SHARPIT-APP/Resources/exercise-thumb-<motion>.heic (192 px, a sixth of a PNG's weight), the picture lists show.
# Run after scripts/exercise-motions.py changed a motion:
#   scripts/exercise-thumbs.sh <booted simulator udid> <path to a Debug SharpIt.app> [dark]
# With « dark », the simulator is put in dark appearance and each still is written as
# exercise-thumb-<motion>-dark.heic, on the dark tile (the app picks it in the dark); the simulator
# is put back in light appearance at the end.
# The app's `exercise-thumbs` demo lays fifteen stills a page on a fixed grid; each cell is cut out.
set -e
zmodload zsh/mathfunc
device=$1; app=$2; mode=${3:-light}
suffix=""; darkflag=NO
if [[ $mode == dark ]]; then suffix="-dark"; darkflag=YES; xcrun simctl ui $device appearance dark; else xcrun simctl ui $device appearance light; fi
here=${0:A:h}; root=${here:h}
out=$root/SHARPIT-APP/Resources
work=$(mktemp -d)
names=($(python3 -I -c "import json,sys;print(' '.join(sorted(json.load(open(sys.argv[1]))['motions'])))" $out/exercise-motions.json))
xcrun simctl install $device $app
if [[ $mode == dark ]]; then rm -f $out/exercise-thumb-*-dark.png(N) $out/exercise-thumb-*-dark.heic(N)
else rm -f $out/exercise-thumb-*.png(N) $out/exercise-thumb-*.heic~*-dark.heic(N); fi

# One cell of a page's screenshot: 120 pt from (21, 100) on a 402 pt wide screen.
cut() {  # shot, index on the page, target
  local width=$(sips -g pixelWidth $1 | awk '/pixelWidth/ {print $2}')
  local scale=$((width / 402.0)) cell
  cell=$((int(120 * scale)))
  sips -c $cell $cell --cropOffset $((int((100 + 120 * ($2 / 3)) * scale))) $((int((21 + 120 * ($2 % 3)) * scale))) $1 --out $3 >/dev/null
}

for page in {0..$(( (${#names} - 1) / 15 ))}; do
  xcrun simctl terminate $device app.sharpit.ios 2>/dev/null || true
  xcrun simctl launch $device app.sharpit.ios -SharpitScreenDemo exercise-thumbs -SharpitThumbPage $page -SharpitThumbDark $darkflag >/dev/null
  # The launch splash is a flat picture: wait until the page's first cell holds a figure.
  for try in {1..12}; do
    sleep 5
    xcrun simctl io $device screenshot $work/page.png >/dev/null 2>&1
    cut $work/page.png 0 $work/probe.png
    [[ $(stat -f%z $work/probe.png) -gt 20000 ]] && break
  done
  sleep 3
  xcrun simctl io $device screenshot $work/page.png >/dev/null 2>&1
  for index in {0..14}; do
    name=$names[$((page * 15 + index + 1))]
    [[ -z $name ]] && break
    cut $work/page.png $index $out/exercise-thumb-$name$suffix.png
    sips -z 192 192 $out/exercise-thumb-$name$suffix.png >/dev/null
    sips -s format heic -s formatOptions 80 $out/exercise-thumb-$name$suffix.png --out $out/exercise-thumb-$name$suffix.heic >/dev/null
    rm $out/exercise-thumb-$name$suffix.png
  done
done
[[ $mode == dark ]] && xcrun simctl ui $device appearance light
echo "$(ls $out/exercise-thumb-*$suffix.heic | wc -l | tr -d ' ') thumbnails"
