#!/bin/sh
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# Puts TinyASR's static library for this system into
# ThirdParty/tinyasr/lib/<platform>/libtinyasr.a.
#
# TinyASR is written in Rust and needs a newer compiler than most systems
# have, so its library is built by this project's workflow
# (.github/workflows/tinyasr.yml) and attached to a release.  This script
# downloads the file for this system and checks it against SHA256SUMS.
# With TINYASR_FROM_SOURCE=1, or when no file is published for this
# system, it builds the library from the pinned sources with cargo
# (Rust 1.89 or newer).
set -eu

top=$(cd "$(dirname "$0")/.." && pwd)
dir="$top/ThirdParty/tinyasr"
platform=$(sh "$top/Tools/tinyasr-platform.sh")
commit=$(sed -n 's/^commit=//p' "$dir/VERSION")
release=$(sed -n 's/^release=//p' "$dir/VERSION")
repo=$(sed -n 's/^repository=//p' "$dir/VERSION")
lib="$dir/lib/$platform/libtinyasr.a"
asset="libtinyasr-$platform.a.gz"

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    sha256 -q "$1"
  fi
}

build_from_source() {
  if ! command -v cargo >/dev/null 2>&1; then
    echo "get-tinyasr: no TinyASR library is published for $platform and cargo is not installed." >&2
    echo "get-tinyasr: install Rust 1.89 or newer (rustup.rs), then build again." >&2
    exit 1
  fi
  src="$top/obj/tinyasr-src"
  if [ ! -d "$src/.git" ] || [ "$(git -C "$src" rev-parse HEAD)" != "$commit" ]; then
    rm -rf "$src"
    mkdir -p "$src"
    git -C "$src" init -q
    git -C "$src" remote add origin "$repo"
    git -C "$src" fetch -q --depth 1 origin "$commit"
    git -C "$src" checkout -q FETCH_HEAD
  fi
  echo "get-tinyasr: building TinyASR $commit with $(cargo --version)"
  (cd "$src" && cargo build --release --features c-api)
  mkdir -p "$(dirname "$lib")"
  cp "$src/target/release/libtinyasr.a" "$lib"
}

if [ "${TINYASR_FROM_SOURCE:-0}" = 1 ]; then
  build_from_source
  exit 0
fi

want=$(awk -v f="$asset" '$2 == f { print $1 }' "$dir/SHA256SUMS")
if [ -z "$want" ]; then
  echo "get-tinyasr: no TinyASR library is published for $platform; building it."
  build_from_source
  exit 0
fi

tmp="$top/obj/$asset"
mkdir -p "$top/obj" "$(dirname "$lib")"
url="https://github.com/probonopd/Dictate/releases/download/$release/$asset"
echo "get-tinyasr: downloading $url"
curl -fL --retry 3 -o "$tmp" "$url"
got=$(sha256_of "$tmp")
if [ "$got" != "$want" ]; then
  rm -f "$tmp"
  echo "get-tinyasr: $asset is not the published file (SHA-256 $got, expected $want)." >&2
  exit 1
fi
gzip -dc "$tmp" > "$lib.part"
mv "$lib.part" "$lib"
rm -f "$tmp"
