#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# What the application and its tests share: the audio source of this system
# and what linking TinyASR needs.  Included with DC_TOP set to this folder.

UNAME_S := $(shell uname -s)
DC_WINDOWS := $(filter MINGW% MSYS% UCRT% CLANG%,$(UNAME_S))

ifneq ($(DC_WINDOWS),)
 DC_THREAD_FLAGS =
 DC_FFMPEG_C = $(DC_TOP)/Sources/DCFFmpegWindows.c
 DC_AUDIO_LIBS = -lwinmm
else
 DC_THREAD_FLAGS = -pthread
 DC_FFMPEG_C = $(DC_TOP)/Sources/DCFFmpeg.c
 DC_AUDIO_LIBS =
endif

TINYASR_PLATFORM := $(shell sh $(DC_TOP)/Tools/tinyasr-platform.sh)
TINYASR_LIB = $(DC_TOP)/ThirdParty/tinyasr/lib/$(TINYASR_PLATFORM)/libtinyasr.a

# TinyASR is a Rust static library: it needs the C library's threads,
# dynamic loading and math.  Rust's unwinder lives in a different library on
# each system.
ifneq ($(DC_WINDOWS),)
 TINYASR_SYSLIBS = -lws2_32 -luserenv -lntdll -ldbghelp -lsynchronization
else
 TINYASR_SYSLIBS = -lpthread -lm
endif
ifeq ($(UNAME_S),Linux)
 TINYASR_SYSLIBS += -ldl
endif
ifneq ($(filter FreeBSD NextBSD,$(UNAME_S)),)
 TINYASR_SYSLIBS += -lgcc_s
endif
ifeq ($(UNAME_S),OpenBSD)
 TINYASR_SYSLIBS += -lc++abi
endif
