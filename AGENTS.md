# AGENTS.md

Dictate: speech to text on the Gershwin desktop, with TinyASR. GNUstep
Makefiles, ARC (`-fobjc-arc`) in the application, manual retain/release in
the test tools (the ObjectTesting macros need it).

## Layout

- `Sources/DC*`: the model is Foundation only and tested headless:
  `DCVoiceCatalog` (the languages and voices of `Resources/Voices.plist`),
  `DCVoiceStore` (download, check, unpack, remove voices), `DCTranscript`
  (text from TinyASR's events), `DCDictationMachine` (every state and event
  of the window, as a table), `DCRecognizer` (TinyASR on one serial queue),
  `DCMicrophone` and `DCFFmpeg.c` (sound through the `ffmpeg` command),
  `DCFetch.c` (libcurl, SHA-256, gunzip). The window is
  `DCWindowController`, `DCRecordButton` and `DCVoicePromptView`.
- What the window shows follows `DCDictationMachine`: add a state or event
  there (and to `t_Model`) before the window uses it.
- Layout values come from `Sources/AppearanceMetrics.h` (copied from
  gershwin-components) and `Sources/DCLayout.h`; never write numbers into
  the code.
- `Resources/Voices.plist` pins the model revision on Hugging Face, with the
  size and SHA-256 of each file. Property lists get no comments.
- `ThirdParty/tinyasr`: the pinned commit, its header and license, and
  `SHA256SUMS` of the published libraries. The libraries themselves are not
  committed; `Tools/get-tinyasr.sh` fetches or builds them.
  `Tools/build-tinyasr.sh` cross-builds all of them on Linux with the nightly
  toolchain named in `VERSION`. New files get a new `release` name there, so
  older commits keep finding the files their checksums name.

## Rules

- Each text the user sees goes into `English.lproj` and `German.lproj`,
  same keys, same order; `t_Strings` checks it.
- New files: `Copyright (c) 2026 Simon Peter / SPDX-License-Identifier:
  BSD-2-Clause`. Never copy TinyASR code into `Sources`.
- No em dashes; commit messages `Area: short summary`.
- No new dependencies: ffmpeg, libcurl and zlib are all.
- The workflows start by hand only.

## Tests

`gmake check`, or in `Tests/Unit`: `gmake`, then run each `./obj/t_*`.
`t_Speech` needs `DICTATE_TEST_VOICES` and `flite`, and says SKIP without
them. To try the window without a microphone, set the default
`DCMicrophoneInput` to ffmpeg input arguments, for example
`defaults write io.github.probonopd.Dictate DCMicrophoneInput '("-re", "-i", "/path/speech.wav")'`,
and `DCVoicesDirectory` to a folder of voices.

Windows: `Sources/DCFFmpegWindows.c` stands in for `DCFFmpeg.c` (see
`dictate.make`), C functions take paths through `DCPath()`, and
`Tools/windows/` builds and tests the zip; `.github/workflows/windows.yml`
runs only by hand.
The Windows zip carries the English and German voices in the application's
`Resources/Voices` (`Tools/windows/get-voices.sh`); `DCVoiceStore` reads
them there, and a downloaded file of the same name goes first.
