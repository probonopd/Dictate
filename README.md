# Dictate

Speak, and your words appear. Dictate turns speech into text right on your
computer: nothing you say is sent anywhere.

Click the microphone (or press Command-R), speak, and click it again when
you are done. A sound says that the microphone opened or closed. Each
recording starts on an empty page (Undo brings the old text back), and
the words appear while you speak.
The words still being heard are gray until they are final. Drop an
audio file on the window, or choose File > Transcribe Audio File, to have a
recording written out.

The first time you use a language, Dictate offers to download its voice
(between 20 and 60 MB, once). It understands 92 languages and dialects;
choose yours from the menu at the top right. The text is kept between
launches. Copy All puts it on the pasteboard, and Dictation > Copy Text
When Done does that after each dictation.

Speech recognition is [TinyASR](https://github.com/dkaraush/tinyasr) with
the models published at
[TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR).

## Building

Dictate is built with GNUstep Make on the Gershwin desktop:

    gmake
    sudo gmake install

It needs ffmpeg at run time (for the microphone and for audio files), and
libcurl and zlib to build.

TinyASR is written in Rust and needs Rust 1.89 or newer, newer than most
systems ship. So the build downloads TinyASR's static library for your
system from this repository's releases and checks it against
`ThirdParty/tinyasr/SHA256SUMS`. Where none is published, or with
`TINYASR_FROM_SOURCE=1`, it builds the library from the pinned sources
(`ThirdParty/tinyasr/VERSION`) with `cargo`.

The published libraries are for x86-64 and aarch64 on Linux (glibc),
FreeBSD (and GhostBSD, NextBSD), OpenBSD and Windows (MSYS2). They are all
cross-built on one Linux computer with `Tools/build-tinyasr.sh`.

## Tests

    gmake check

runs the unit tests in `Tests/Unit`. `t_Speech` also needs the voices: set
`DICTATE_TEST_VOICES` to a folder holding `en-ru-uk.tzf`,
`silero_vad.onnx` and `tinypar.tpar` (as Dictate keeps them in the
`Dictate/Voices` folder of Application Support), and install `flite`.

## License

Dictate's own sources are under the BSD 2-Clause license (see each file).
TinyASR is under the GNU General Public License, version 3 or later, and is
linked into the application, so Dictate as a whole is distributed under
the GPL 3.0 or later (`LICENSE`).

## Windows

The releases hold `Dictate-Windows-x86_64.zip`: unpack it anywhere and
start `Dictate.exe`.  English and German work without a download.  It is made by the Windows workflow (Actions, Windows,
Run workflow), which also runs it on Windows and under Wine first.
