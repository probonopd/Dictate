#!/bin/sh
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# Prints the name under which TinyASR's library for this system is kept:
# the system and the processor, as in "linux-x86_64" or "freebsd-amd64".
os=$(uname -s | tr '[:upper:]' '[:lower:]')
arch=$(uname -m)
case "$arch" in
  amd64) arch=x86_64 ;;
  arm64) arch=aarch64 ;;
esac
echo "$os-$arch"
