#!/bin/sh
#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# The voices the Windows download comes with, English and German, and the
# files every voice needs, checked against Resources/Voices.plist as the
# application checks its own downloads.
#
#   get-voices.sh <folder>
set -e

mkdir -p "$1"
catalog=Resources/Voices.plist
revision=$(sed -n 's/^ *Revision = \([0-9a-f]*\);.*/\1/p' $catalog)
base=https://huggingface.co/TelegramMessenger/TinyASR
for file in en-ru-uk.tzf fr-de.tzf silero_vad.onnx tinypar.tpar; do
  sum=$(sed -n "s|.*File = \"models/$file.gz\";.*SHA256 = \([0-9a-f]*\);.*|\1|p" $catalog)
  curl -fsSL -o "$1/$file.gz" "$base/resolve/$revision/models/$file.gz"
  echo "$sum  $1/$file.gz" | sha256sum -c -
  gzip -df "$1/$file.gz"
done
# The voices' license and attribution go wherever they go.
curl -fsSL -o "$1/LICENSE" "$base/resolve/$revision/LICENSE"
curl -fsSL -o "$1/README.md" "$base/resolve/$revision/README.md"
