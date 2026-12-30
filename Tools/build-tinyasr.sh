#!/bin/sh
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# Cross-builds TinyASR's static library for every system Dictate runs on,
# into out/libtinyasr-PLATFORM.a.gz, and writes out/SHA256SUMS.
#
# One Linux computer is enough: TinyASR has no dependencies and a static
# library is not linked, so no C cross compiler or system root is needed.
# Rust ships no standard library for several of the targets, so it is built
# here from source (-Zbuild-std), which takes a nightly toolchain with the
# rust-src component.  TOOLCHAIN overrides the one named in VERSION.
set -eu

top=$(cd "$(dirname "$0")/.." && pwd)
version="$top/ThirdParty/tinyasr/VERSION"
commit=$(sed -n 's/^commit=//p' "$version")
repo=$(sed -n 's/^repository=//p' "$version")
toolchain=${TOOLCHAIN:-$(sed -n 's/^toolchain=//p' "$version")}
src="$top/obj/tinyasr-src"
out="$top/out"

rm -rf "$src" "$out"
mkdir -p "$src" "$out"
git -C "$src" init -q
git -C "$src" remote add origin "$repo"
git -C "$src" fetch -q --depth 1 origin "$commit"
git -C "$src" checkout -q FETCH_HEAD

for pair in \
  linux-x86_64:x86_64-unknown-linux-gnu \
  linux-aarch64:aarch64-unknown-linux-gnu \
  freebsd-x86_64:x86_64-unknown-freebsd \
  freebsd-aarch64:aarch64-unknown-freebsd \
  openbsd-x86_64:x86_64-unknown-openbsd \
  openbsd-aarch64:aarch64-unknown-openbsd \
  windows-x86_64:x86_64-pc-windows-gnu \
  windows-aarch64:aarch64-pc-windows-gnullvm
do
  platform=${pair%%:*}
  target=${pair#*:}
  echo "build-tinyasr: $platform"
  (cd "$src" && cargo "+$toolchain" build -j "${JOBS:-2}" --release \
     --features c-api -Zbuild-std=std,panic_abort --target "$target")
  gzip -9n < "$src/target/$target/release/libtinyasr.a" \
    > "$out/libtinyasr-$platform.a.gz"
done

(cd "$out" && sha256sum *.a.gz > SHA256SUMS && cat SHA256SUMS)
