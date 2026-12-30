#!/bin/sh
#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# The English voice for the Windows test runs, which have nobody to click
# the download button.  File names and revision as in Resources/Voices.plist.
#
#   get-voices.sh <folder>
set -e

mkdir -p "$1"
revision=$(sed -n 's/^ *Revision = \([0-9a-f]*\);.*/\1/p' Resources/Voices.plist)
for file in en-ru-uk.tzf silero_vad.onnx tinypar.tpar; do
  curl -fsSL "https://huggingface.co/TelegramMessenger/TinyASR/resolve/$revision/models/$file.gz" \
    | gzip -dc > "$1/$file"
done
