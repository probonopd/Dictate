#!/bin/sh
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# build-tinyasr.sh PLATFORM: builds TinyASR at the pinned commit and leaves
# out/libtinyasr-PLATFORM.a.gz.  Used by tinyasr.yml on every system.
set -eu

platform=$1
top=$(pwd)
commit=$(sed -n 's/^commit=//p' ThirdParty/tinyasr/VERSION)
repo=$(sed -n 's/^repository=//p' ThirdParty/tinyasr/VERSION)

rm -rf build out
mkdir -p build out
cd build
git init -q
git remote add origin "$repo"
git fetch -q --depth 1 origin "$commit"
git checkout -q FETCH_HEAD
cargo --version
cargo build --release --features c-api
gzip -9n < target/release/libtinyasr.a > "$top/out/libtinyasr-$platform.a.gz"
ls -l "$top/out"
