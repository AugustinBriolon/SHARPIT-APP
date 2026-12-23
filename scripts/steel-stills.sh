#!/bin/zsh
# Takes the picture of every exercise movement in steel, on a clear ground, light and dark, and writes
# them to SHARPIT-APP/Resources/Steel/steel-still-<motion>[-dark].heic, the pictures the steel lists show.
# Run after scripts/exercise-motions.py changed a movement, or the steel changed:
#   scripts/steel-stills.sh <booted simulator udid> <path to a Debug SharpIt.app>
set -e
device=$1; app=$2
out=${0:A:h:h}/SHARPIT-APP/Resources/Steel
xcrun simctl install $device $app
xcrun simctl terminate $device app.sharpit.ios 2>/dev/null || true
stills=$(xcrun simctl get_app_container $device app.sharpit.ios data)/Documents/stills
rm -f $stills/report.txt
xcrun simctl launch $device app.sharpit.ios -SharpitSteelDemo stills >/dev/null
for try in {1..240}; do [[ -f $stills/report.txt ]] && break; sleep 1; done
grep -q '^done' $stills/report.txt || { cat $stills/report.txt; exit 1 }
mkdir -p $out; rm -f $out/steel-still-*.heic(N)
ls $stills/*.png | xargs -P 6 -I {} zsh -c 'sips -s format heic -s formatOptions 65 "$1" --out "$2/${1:t:r}.heic" >/dev/null' _ {} $out
echo "$(ls $out/steel-still-*.heic | wc -l | tr -d ' ') pictures, $(du -sh $out | cut -f1)"
