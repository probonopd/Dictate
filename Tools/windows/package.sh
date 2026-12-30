#!/bin/sh
#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# Makes the zip for Windows from a /System that holds the GNUstep stack and
# the installed Dictate: adds ffmpeg, the voices, the MinGW DLLs and Dictate.exe at the
# top.  Run in the MSYS2 UCRT64 shell.
#
#   package.sh <gershwin-developer> <voices> <zip>
set -e

[ $# -eq 3 ] || { echo "usage: $0 <gershwin-developer> <voices> <zip>" >&2; exit 2; }
DEVELOPER="$1"
VOICES="$2"
ZIP="$3"
HERE="$(cd "$(dirname "$0")" && pwd)"

test -f /System/Library/Sounds/Submarine.wav
test -x /System/Applications/Dictate.app/Dictate.exe
# Voices in the application need no download.
mkdir -p /System/Applications/Dictate.app/Resources/Voices
cp "$VOICES"/* /System/Applications/Dictate.app/Resources/Voices/
# Before the bundling, which looks for the DLLs of every program there.
cp "$MINGW_PREFIX/bin/ffmpeg.exe" "$MINGW_PREFIX/bin/ffprobe.exe" /System/Library/Tools/
clang -O2 -Wall -municode -mwindows "$HERE/launcher.c" -o /System/Dictate.exe
sh "$DEVELOPER/Library/Scripts/windows-bundle-runtime.sh"
( cd /System && zip -qr "$ZIP" . )
ls -l "$ZIP"
