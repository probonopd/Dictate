/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Getting a voice file: the download (libcurl), the check of its SHA-256
 * against the catalog and the unpacking of the gzip file (zlib).  C only,
 * so it runs on any thread.
 */

#ifndef DC_FETCH_H
#define DC_FETCH_H

#include <stddef.h>
#include <stdint.h>

/* Called while downloading; return nonzero to stop.  `total` is 0 while
   the size is not known. */
typedef int (*dc_fetch_progress)(void *ctx, uint64_t done, uint64_t total);

enum
{
  DC_FETCH_OK = 0,
  DC_FETCH_CANCELLED = 1,
  DC_FETCH_FAILED = -1
};

/* Downloads `url` into `path` (replacing it).  On failure the reason is
   in `err` and `path` is removed. */
int dc_fetch_url(const char *url, const char *path, dc_fetch_progress fn,
                 void *ctx, char *err, size_t err_len);

/* The SHA-256 of a file as 64 lower-case hex digits.  Returns 0, or -1
   when the file cannot be read. */
int dc_sha256_file(const char *path, char hex[65]);

/* The SHA-256 of a buffer. */
void dc_sha256(const void *data, size_t len, uint8_t out[32]);

/* Unpacks the gzip file `gz` into `out` (replacing it).  Returns 0, or -1
   with the reason in `err` (and `out` removed). */
int dc_gunzip_file(const char *gz, const char *out, char *err, size_t err_len);

/* rename() that also replaces an existing file on every system. */
int dc_replace_file(const char *from, const char *to);

#endif
