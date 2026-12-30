#
# Copyright (c) 2026 Simon Peter
#
# SPDX-License-Identifier: BSD-2-Clause
#
# GNUmakefile for Dictate: speak, and your words appear.
#
# Speech is recognized by TinyASR, linked in statically.  Its library is
# built from Rust sources, so it is not built here: Tools/get-tinyasr.sh
# fetches the one built for this system from this project's releases
# (checked against ThirdParty/tinyasr/SHA256SUMS), or builds it when a
# recent enough cargo is installed (TINYASR_FROM_SOURCE=1).

# sudo drops GNUSTEP_MAKEFILES and the PATH to the GNUstep tools.
ifeq ($(GNUSTEP_MAKEFILES),)
 export PATH := $(PATH):/System/Library/Tools
 GNUSTEP_MAKEFILES := $(shell gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null || /System/Library/Tools/gnustep-config --variable=GNUSTEP_MAKEFILES 2>/dev/null)
endif
ifeq ($(GNUSTEP_MAKEFILES),)
 GNUSTEP_MAKEFILES := /System/Library/Makefiles
endif
export GNUSTEP_MAKEFILES

include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Dictate
PACKAGE_NAME = Dictate
Dictate_PRINCIPAL_CLASS = NSApplication
Dictate_APPLICATION_ICON = Dictate.png
Dictate_RESOURCE_FILES = Resources/Voices.plist obj/Icons/Dictate.png
Dictate_LANGUAGES = English German
Dictate_LOCALIZED_RESOURCE_FILES = Localizable.strings

DC_OBJC = \
	Sources/DCThreads.m \
	Sources/DCFormat.m \
	Sources/DCVoiceCatalog.m \
	Sources/DCVoiceStore.m \
	Sources/DCTranscript.m \
	Sources/DCDictationMachine.m \
	Sources/DCRecognizer.m \
	Sources/DCMicrophone.m \
	Sources/DCRecordButton.m \
	Sources/DCVoicePromptView.m \
	Sources/DCWindowController.m \
	Sources/DCAppDelegate.m \
	Sources/main.m

Dictate_OBJC_FILES = $(DC_OBJC)
Dictate_C_FILES = Sources/DCFetch.c Sources/DCFFmpeg.c

$(foreach f,$(DC_OBJC),$(eval $(f)_FILE_FLAGS += -fobjc-arc -fobjc-arc-exceptions))

TINYASR_PLATFORM := $(shell sh Tools/tinyasr-platform.sh)
TINYASR_LIB = ThirdParty/tinyasr/lib/$(TINYASR_PLATFORM)/libtinyasr.a

# TinyASR is a Rust static library: it needs the C library's threads,
# dynamic loading and math.
UNAME_S := $(shell uname -s)
# Rust's unwinder lives in a different library on each system.
TINYASR_SYSLIBS = -lpthread -lm
ifeq ($(UNAME_S),Linux)
 TINYASR_SYSLIBS += -ldl
endif
ifneq ($(filter FreeBSD NextBSD,$(UNAME_S)),)
 TINYASR_SYSLIBS += -lgcc_s
endif
ifeq ($(UNAME_S),OpenBSD)
 TINYASR_SYSLIBS += -lc++abi
endif
ifneq ($(filter MINGW% MSYS% UCRT% CLANG%,$(UNAME_S)),)
 TINYASR_SYSLIBS += -lws2_32 -luserenv -lntdll -ldbghelp -lsynchronization
endif

DC_CURL_CFLAGS := $(shell pkg-config --cflags libcurl 2>/dev/null)
DC_CURL_LIBS := $(shell pkg-config --libs libcurl 2>/dev/null)
ifeq ($(strip $(DC_CURL_LIBS)),)
 DC_CURL_LIBS := -lcurl
endif

ADDITIONAL_INCLUDE_DIRS += -ISources -IThirdParty/tinyasr/include $(DC_CURL_CFLAGS)
ADDITIONAL_OBJCFLAGS += -Wall
ADDITIONAL_CFLAGS += -Wall -std=gnu11 -pthread
ADDITIONAL_LDFLAGS += -pthread
ADDITIONAL_GUI_LIBS += $(TINYASR_LIB) $(DC_CURL_LIBS) -lz $(TINYASR_SYSLIBS)

-include GNUmakefile.preamble

include $(GNUSTEP_MAKEFILES)/application.make

-include GNUmakefile.postamble

# Defined after application.make so these rules do not become the
# default goal.
$(TINYASR_LIB):
	@sh Tools/get-tinyasr.sh

# The icon is drawn from its SVG source at build time with svgconvert,
# which every Gershwin system has in /System/Library/Tools.
SVGCONVERT := $(shell command -v svgconvert 2>/dev/null || { test -x /System/Library/Tools/svgconvert && echo /System/Library/Tools/svgconvert; })

obj/Icons/%.png: Resources/%.svg
	@test -n "$(SVGCONVERT)" || { echo "error: svgconvert not found in PATH or /System/Library/Tools; Dictate draws its icon with it" >&2; exit 1; }
	@mkdir -p obj/Icons
	@$(SVGCONVERT) -background none $< -resize 128x128 $@

before-all:: $(TINYASR_LIB) obj/Icons/Dictate.png

check::
	@$(MAKE) -C Tests/Unit
	@cd Tests/Unit && for t in obj/t_*; do ./$$t || exit 1; done
