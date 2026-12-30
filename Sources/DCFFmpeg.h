/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Audio through the ffmpeg command: from the microphone while dictating,
 * from a file when one is transcribed.  It always delivers what TinyASR
 * takes, mono float samples at 16 kHz.  C only.
 */

#ifndef DC_FFMPEG_H
#define DC_FFMPEG_H

#include <stddef.h>

#define DC_SAMPLE_RATE 16000

typedef struct dc_ffmpeg dc_ffmpeg;

/* Whether a program can be found on the PATH. */
int dc_have_program(const char *name);

/* The ffmpeg arguments that open the microphone on this system, ending
   in NULL ("-f", "alsa", "-i", "default", NULL on Linux).  `device` may
   be NULL for the system's default. */
const char *const *dc_microphone_args(const char *device);

/* The command that plays the WAV file `path` on this system, program name
   first, ending in NULL. */
const char *const *dc_player_args(const char *path);

#ifdef _WIN32
/* Windows has no such command: plays the file itself, without waiting. */
int dc_play_sound(const char *path);
#endif

/* Starts ffmpeg with the given input arguments (ending in NULL).  NULL on
   failure, with the reason in `err`. */
dc_ffmpeg *dc_ffmpeg_open(const char *const *input_args, char *err, size_t err_len);

/* Reads up to `max` samples, waiting for them.  Returns 0 once ffmpeg has
   ended and everything it sent is read. */
size_t dc_ffmpeg_read(dc_ffmpeg *f, float *buf, size_t max);

/* Asks ffmpeg to end, as an interrupt does: it still sends the audio it
   holds, which dc_ffmpeg_read then returns. */
void dc_ffmpeg_stop(dc_ffmpeg *f);

/* Waits for ffmpeg and frees `f`.  Returns 0 when it ended well (or was
   stopped); otherwise -1, with its last message in `err`. */
int dc_ffmpeg_close(dc_ffmpeg *f, char *err, size_t err_len);

/* The duration of a media file in seconds (ffprobe), or -1. */
double dc_media_duration(const char *path);

#endif
