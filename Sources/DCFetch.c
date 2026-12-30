/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include "DCFetch.h"

#include <curl/curl.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <zlib.h>

#ifdef _WIN32
#include <windows.h>
#endif

/* ---- download ---------------------------------------------------- */

typedef struct
{
  dc_fetch_progress fn;
  void *ctx;
  int cancelled;
} FetchState;

static size_t
write_cb(void *ptr, size_t size, size_t nmemb, void *stream)
{
  return fwrite(ptr, size, nmemb, (FILE *)stream);
}

static int
progress_cb(void *clientp, curl_off_t dltotal, curl_off_t dlnow,
            curl_off_t ultotal, curl_off_t ulnow)
{
  FetchState *st = clientp;

  (void)ultotal;
  (void)ulnow;
  if (st->fn != NULL
      && st->fn(st->ctx, (uint64_t)dlnow, (uint64_t)dltotal) != 0)
    {
      st->cancelled = 1;
      return 1;
    }
  return 0;
}

int
dc_fetch_url(const char *url, const char *path, dc_fetch_progress fn,
             void *ctx, char *err, size_t err_len)
{
  static int curl_ready = 0;
  char curl_err[CURL_ERROR_SIZE] = "";
  FetchState st = { fn, ctx, 0 };
  CURL *curl;
  CURLcode rc;
  FILE *out;
  long status = 0;

  if (!curl_ready)
    {
      curl_global_init(CURL_GLOBAL_DEFAULT);
      curl_ready = 1;
    }
  out = fopen(path, "wb");
  if (out == NULL)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      return DC_FETCH_FAILED;
    }
  curl = curl_easy_init();
  if (curl == NULL)
    {
      fclose(out);
      unlink(path);
      snprintf(err, err_len, "the download could not be started");
      return DC_FETCH_FAILED;
    }
  curl_easy_setopt(curl, CURLOPT_URL, url);
  curl_easy_setopt(curl, CURLOPT_FOLLOWLOCATION, 1L);
  curl_easy_setopt(curl, CURLOPT_MAXREDIRS, 10L);
  curl_easy_setopt(curl, CURLOPT_FAILONERROR, 1L);
  curl_easy_setopt(curl, CURLOPT_WRITEFUNCTION, write_cb);
  curl_easy_setopt(curl, CURLOPT_WRITEDATA, out);
  curl_easy_setopt(curl, CURLOPT_NOPROGRESS, 0L);
  curl_easy_setopt(curl, CURLOPT_XFERINFOFUNCTION, progress_cb);
  curl_easy_setopt(curl, CURLOPT_XFERINFODATA, &st);
  curl_easy_setopt(curl, CURLOPT_ERRORBUFFER, curl_err);
  curl_easy_setopt(curl, CURLOPT_CONNECTTIMEOUT, 30L);
  /* A connection that stalls is given up after a minute below 1 KB/s,
     rather than a whole download being limited in time. */
  curl_easy_setopt(curl, CURLOPT_LOW_SPEED_LIMIT, 1024L);
  curl_easy_setopt(curl, CURLOPT_LOW_SPEED_TIME, 60L);
  curl_easy_setopt(curl, CURLOPT_USERAGENT, "Dictate/1.0");
#ifdef _WIN32
  /* The certificates of the computer: there is no bundle file to carry. */
  curl_easy_setopt(curl, CURLOPT_SSL_OPTIONS, (long)CURLSSLOPT_NATIVE_CA);
#endif
  rc = curl_easy_perform(curl);
  curl_easy_getinfo(curl, CURLINFO_RESPONSE_CODE, &status);
  curl_easy_cleanup(curl);
  if (fclose(out) != 0 && rc == CURLE_OK)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      unlink(path);
      return DC_FETCH_FAILED;
    }
  if (rc == CURLE_OK)
    {
      return DC_FETCH_OK;
    }
  unlink(path);
  if (st.cancelled)
    {
      return DC_FETCH_CANCELLED;
    }
  if (rc == CURLE_HTTP_RETURNED_ERROR && status > 0)
    {
      snprintf(err, err_len, "the server answered %ld", status);
    }
  else
    {
      snprintf(err, err_len, "%s",
               curl_err[0] ? curl_err : curl_easy_strerror(rc));
    }
  return DC_FETCH_FAILED;
}

int
dc_replace_file(const char *from, const char *to)
{
#ifdef _WIN32
  /* rename() refuses to replace a file here. */
  return MoveFileExA(from, to, MOVEFILE_REPLACE_EXISTING) ? 0 : -1;
#else
  return rename(from, to);
#endif
}

/* ---- SHA-256 (FIPS 180-4) ----------------------------------------- */

typedef struct
{
  uint32_t h[8];
  uint64_t len;
  uint8_t buf[64];
  size_t fill;
} Sha256;

static const uint32_t K[64] = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
};

#define ROR(x, n) (((x) >> (n)) | ((x) << (32 - (n))))

static void
sha256_block(Sha256 *s, const uint8_t *p)
{
  uint32_t w[64], a, b, c, d, e, f, g, h;
  int i;

  for (i = 0; i < 16; i++)
    {
      w[i] = (uint32_t)p[4 * i] << 24 | (uint32_t)p[4 * i + 1] << 16
        | (uint32_t)p[4 * i + 2] << 8 | (uint32_t)p[4 * i + 3];
    }
  for (i = 16; i < 64; i++)
    {
      uint32_t s0 = ROR(w[i - 15], 7) ^ ROR(w[i - 15], 18) ^ (w[i - 15] >> 3);
      uint32_t s1 = ROR(w[i - 2], 17) ^ ROR(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
  a = s->h[0]; b = s->h[1]; c = s->h[2]; d = s->h[3];
  e = s->h[4]; f = s->h[5]; g = s->h[6]; h = s->h[7];
  for (i = 0; i < 64; i++)
    {
      uint32_t t1 = h + (ROR(e, 6) ^ ROR(e, 11) ^ ROR(e, 25))
        + ((e & f) ^ (~e & g)) + K[i] + w[i];
      uint32_t t2 = (ROR(a, 2) ^ ROR(a, 13) ^ ROR(a, 22))
        + ((a & b) ^ (a & c) ^ (b & c));
      h = g; g = f; f = e; e = d + t1;
      d = c; c = b; b = a; a = t1 + t2;
    }
  s->h[0] += a; s->h[1] += b; s->h[2] += c; s->h[3] += d;
  s->h[4] += e; s->h[5] += f; s->h[6] += g; s->h[7] += h;
}

static void
sha256_init(Sha256 *s)
{
  static const uint32_t iv[8] = {
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
  };
  memcpy(s->h, iv, sizeof iv);
  s->len = 0;
  s->fill = 0;
}

static void
sha256_update(Sha256 *s, const uint8_t *p, size_t n)
{
  s->len += n;
  while (n > 0)
    {
      size_t take = 64 - s->fill;
      if (take > n)
        {
          take = n;
        }
      memcpy(s->buf + s->fill, p, take);
      s->fill += take;
      p += take;
      n -= take;
      if (s->fill == 64)
        {
          sha256_block(s, s->buf);
          s->fill = 0;
        }
    }
}

static void
sha256_final(Sha256 *s, uint8_t out[32])
{
  uint64_t bits = s->len * 8;
  uint8_t pad = 0x80, zero = 0, lenbuf[8];
  int i;

  sha256_update(s, &pad, 1);
  while (s->fill != 56)
    {
      sha256_update(s, &zero, 1);
    }
  for (i = 0; i < 8; i++)
    {
      lenbuf[i] = (uint8_t)(bits >> (56 - 8 * i));
    }
  sha256_update(s, lenbuf, 8);
  for (i = 0; i < 8; i++)
    {
      out[4 * i] = (uint8_t)(s->h[i] >> 24);
      out[4 * i + 1] = (uint8_t)(s->h[i] >> 16);
      out[4 * i + 2] = (uint8_t)(s->h[i] >> 8);
      out[4 * i + 3] = (uint8_t)s->h[i];
    }
}

void
dc_sha256(const void *data, size_t len, uint8_t out[32])
{
  Sha256 s;

  sha256_init(&s);
  sha256_update(&s, data, len);
  sha256_final(&s, out);
}

int
dc_sha256_file(const char *path, char hex[65])
{
  static const char digits[] = "0123456789abcdef";
  uint8_t buf[65536], sum[32];
  Sha256 s;
  FILE *f = fopen(path, "rb");
  size_t n;
  int i;

  if (f == NULL)
    {
      return -1;
    }
  sha256_init(&s);
  while ((n = fread(buf, 1, sizeof buf, f)) > 0)
    {
      sha256_update(&s, buf, n);
    }
  if (ferror(f))
    {
      fclose(f);
      return -1;
    }
  fclose(f);
  sha256_final(&s, sum);
  for (i = 0; i < 32; i++)
    {
      hex[2 * i] = digits[sum[i] >> 4];
      hex[2 * i + 1] = digits[sum[i] & 15];
    }
  hex[64] = '\0';
  return 0;
}

/* ---- gunzip ------------------------------------------------------- */

int
dc_gunzip_file(const char *gz, const char *out_path, char *err, size_t err_len)
{
  char buf[65536];
  gzFile in;
  FILE *out;
  int n;

  err[0] = '\0';
  in = gzopen(gz, "rb");
  if (in == NULL)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      return -1;
    }
  out = fopen(out_path, "wb");
  if (out == NULL)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      gzclose(in);
      return -1;
    }
  while ((n = gzread(in, buf, sizeof buf)) > 0)
    {
      if (fwrite(buf, 1, (size_t)n, out) != (size_t)n)
        {
          snprintf(err, err_len, "%s", strerror(errno));
          n = -1;
          break;
        }
    }
  if (n == 0)
    {
      int zerr = Z_OK;

      /* A file cut short ends like a whole one; zlib tells them apart. */
      gzerror(in, &zerr);
      if (zerr != Z_OK && zerr != Z_STREAM_END)
        {
          n = -1;
        }
    }
  if (n < 0)
    {
      int zerr = Z_OK;
      const char *msg = gzerror(in, &zerr);

      if (zerr != Z_OK && err[0] == '\0')
        {
          snprintf(err, err_len, "the file is damaged (%s)", msg);
        }
      else if (err[0] == '\0')
        {
          snprintf(err, err_len, "the file is damaged");
        }
      gzclose(in);
      fclose(out);
      unlink(out_path);
      return -1;
    }
  gzclose(in);
  if (fclose(out) != 0)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      unlink(out_path);
      return -1;
    }
  return 0;
}
