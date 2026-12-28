# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# Dictate's unit tests.  Build with "gmake", then run each ./obj/t_* tool
# (or "gmake check" at the top).  t_Model, t_Strings and t_Fetch are headless and need
# no network; t_Audio needs ffmpeg; t_Speech needs TinyASR's library, the
# voices in DICTATE_TEST_VOICES and flite to speak its sentences, and says
# SKIP without them.

include $(GNUSTEP_MAKEFILES)/common.make

TEST_TOOL_NAME = t_Model t_Strings t_Fetch t_Audio t_Speech

SRC = ../../Sources

ADDITIONAL_CPPFLAGS += -I$(GNUSTEP_MAKEFILES)/TestFramework
ADDITIONAL_INCLUDE_DIRS += -I$(SRC) -I../../ThirdParty/tinyasr/include
ADDITIONAL_OBJCFLAGS += -Wall
ADDITIONAL_CFLAGS += -Wall -std=gnu11 -pthread
ADDITIONAL_LDFLAGS += -pthread

# The sources are built with ARC as they are in the application; the test
# tools are not, because the ObjectTesting macros retain and release
# explicitly.  The flags are keyed by the path each file is listed with.
ARCFLAGS = -DGS_WITH_ARC=1 -fobjc-arc -fobjc-arc-exceptions
ARC_SOURCES = DCThreads DCFormat DCVoiceCatalog DCVoiceStore DCTranscript \
	DCDictationMachine DCRecognizer DCMicrophone
$(foreach f,$(ARC_SOURCES),$(eval $(SRC)/$(f).m_FILE_FLAGS += $(ARCFLAGS)))

TINYASR_PLATFORM := $(shell sh ../../Tools/tinyasr-platform.sh)
TINYASR_LIB = ../../ThirdParty/tinyasr/lib/$(TINYASR_PLATFORM)/libtinyasr.a
UNAME_S := $(shell uname -s)
TINYASR_SYSLIBS = -lpthread -lm
ifeq ($(UNAME_S),Linux)
 TINYASR_SYSLIBS += -ldl
endif

t_Model_OBJC_FILES = t_Model.m $(SRC)/DCVoiceCatalog.m $(SRC)/DCTranscript.m \
	$(SRC)/DCDictationMachine.m $(SRC)/DCFormat.m

t_Strings_OBJC_FILES = t_Strings.m

t_Fetch_OBJC_FILES = t_Fetch.m $(SRC)/DCVoiceCatalog.m $(SRC)/DCVoiceStore.m $(SRC)/DCThreads.m
t_Fetch_C_FILES = $(SRC)/DCFetch.c
t_Fetch_TOOL_LIBS = -lcurl -lz

t_Audio_OBJC_FILES = t_Audio.m $(SRC)/DCMicrophone.m $(SRC)/DCThreads.m
t_Audio_C_FILES = $(SRC)/DCFFmpeg.c
t_Audio_TOOL_LIBS = -lm

t_Speech_OBJC_FILES = t_Speech.m $(SRC)/DCRecognizer.m $(SRC)/DCMicrophone.m \
	$(SRC)/DCThreads.m $(SRC)/DCTranscript.m
t_Speech_C_FILES = $(SRC)/DCFFmpeg.c
t_Speech_TOOL_LIBS = $(TINYASR_LIB) $(TINYASR_SYSLIBS)

include $(GNUSTEP_MAKEFILES)/test-tool.make
