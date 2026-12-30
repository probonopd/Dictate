#!/bin/sh
#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# Runs the Windows zip under Wine and lets it transcribe a sound file.
#
#   wine-test.sh <zip> <voices folder> <speech.wav> <output folder>
#
# Needs wine, an X display and ImageMagick's "import".  Wine's mailslots do
# not carry GNUstep's Distributed Objects, so they go over TCP here, with
# gdomap on port 538 (run as root).
set -e

[ $# -eq 4 ] || { echo "usage: $0 <zip> <voices> <speech.wav> <output>" >&2; exit 2; }
ZIP="$1"; VOICES="$(cd "$2" && pwd)"; WAV="$(realpath "$3")"
mkdir -p "$4"; OUT="$(cd "$4" && pwd)"

WORK="$(mktemp -d)"
trap 'wineserver -k 2>/dev/null; rm -rf "$WORK"' EXIT
unzip -qo "$ZIP" -d "$WORK/System"

export WINEPREFIX="$WORK/prefix" WINEARCH=win64 WINEDEBUG="${WINEDEBUG:--all}"
export WINEDLLOVERRIDES="mscoree,mshtml="
wineboot -i >/dev/null 2>&1
export WINEPATH="$(winepath -w "$WORK/System/Library/Tools")"
cd "$WORK/System"

wine Library/Tools/defaults.exe write NSGlobalDomain NSPortIsMessagePort NO >/dev/null 2>&1
printf '127.0.0.1 255.0.0.0\n' > "$WORK/gdomap-addresses"
wine Library/Tools/gdomap.exe -f -N -d -a "$(winepath -w "$WORK/gdomap-addresses")" > "$OUT/wine-gdomap.log" 2>&1 &
sleep 3
wine Library/Tools/gdnc.exe > "$OUT/wine-gdnc.log" 2>&1 &
sleep 8

wine Applications/Dictate.app/Dictate.exe -DCLanguage en -DCPlaySounds NO \
  -DCVoicesDirectory "$(winepath -w "$VOICES")" -GSFilePath "$(winepath -w "$WAV")" \
  > "$OUT/wine-stdout.log" 2> "$OUT/wine-stderr.log" &

# The text the application keeps is its result.
found=
for i in $(seq 60); do
  sleep 3
  text="$(find "$WINEPREFIX/drive_c" -path '*Dictate/Text.txt' | head -1)"
  if [ -n "$text" ] && grep -qi 'weather' "$text"; then
    found=1
    break
  fi
done
import -window root "$OUT/dictate-wine.png"
[ -n "$text" ] && cp "$text" "$OUT/text.txt"
if [ -z "$found" ]; then
  echo "Dictate did not write the words of the file; its messages:" >&2
  tail -20 "$OUT/wine-stderr.log" >&2
  exit 1
fi
echo "Transcribed: $(cat "$text")"
