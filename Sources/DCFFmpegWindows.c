/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * DCFFmpeg.h on Windows.  Files go through ffmpeg as everywhere; the
 * microphone is read with waveIn, because ffmpeg's DirectShow input has no
 * default device and would need the device's name.
 */

#include "DCFFmpeg.h"

#include <windows.h>
#include <mmsystem.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NBUFFERS 16
#define BUFFER_SAMPLES (DC_SAMPLE_RATE / 20)

struct dc_ffmpeg
{
  /* ffmpeg */
  HANDLE process;
  HANDLE out;
  HANDLE log;             /* ffmpeg's messages, read when it ends */
  unsigned char rest[4];  /* a sample cut by a short read */
  size_t nrest;
  /* microphone */
  HWAVEIN wave;
  HANDLE event;
  WAVEHDR hdr[NBUFFERS];
  short pcm[NBUFFERS][BUFFER_SAMPLES];
  int next;               /* the buffer that fills next */
  size_t used;            /* samples already taken from it */
  int drained;            /* the device was reset after a stop */

  volatile LONG stopped;
};

static WCHAR *
wide(const char *s)
{
  int n = MultiByteToWideChar(CP_UTF8, 0, s, -1, NULL, 0);
  WCHAR *w = calloc(n > 0 ? n : 1, sizeof *w);

  if (w != NULL && n > 0)
    {
      MultiByteToWideChar(CP_UTF8, 0, s, -1, w, n);
    }
  return w;
}

static void
system_message(DWORD code, char *err, size_t err_len)
{
  DWORD n = FormatMessageA(FORMAT_MESSAGE_FROM_SYSTEM
                           | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, code, 0,
                           err, (DWORD)err_len, NULL);

  if (n == 0)
    {
      snprintf(err, err_len, "Windows error %lu", code);
      return;
    }
  err[strcspn(err, "\r\n")] = '\0';
}

int
dc_have_program(const char *name)
{
  WCHAR *w = wide(name);
  WCHAR path[MAX_PATH];
  int found = w != NULL && SearchPathW(NULL, w, L".exe", MAX_PATH, path, NULL) > 0;

  free(w);
  return found;
}

const char *const *
dc_microphone_args(const char *device)
{
  static const char *args[5];

  args[0] = "-f";
  args[1] = "wavein";
  args[2] = "-i";
  args[3] = device ? device : "default";
  args[4] = NULL;
  return args;
}

int
dc_play_sound(const char *path)
{
  WCHAR *w = wide(path);
  int ok = w != NULL && PlaySoundW(w, NULL, SND_FILENAME | SND_ASYNC | SND_NODEFAULT);

  free(w);
  return ok ? 0 : -1;
}

/* One argument, quoted the way the C runtime of the started program splits
   its command line. */
static void
append_argument(char *line, const char *arg)
{
  char *p = line + strlen(line);
  size_t slashes = 0;

  if (p != line)
    {
      *p++ = ' ';
    }
  *p++ = '"';
  for (; *arg != '\0'; arg++)
    {
      if (*arg == '\\')
        {
          slashes++;
        }
      else
        {
          if (*arg == '"')
            {
              for (slashes++; slashes > 0; slashes--)
                {
                  *p++ = '\\';
                }
            }
          slashes = 0;
        }
      *p++ = *arg;
    }
  for (; slashes > 0; slashes--)
    {
      *p++ = '\\';
    }
  *p++ = '"';
  *p = '\0';
}

/* Starts argv[0] with its output in a pipe and its messages in `log` (or
   nowhere when `log` is NULL). */
static int
spawn(const char *const *argv, HANDLE log, HANDLE *process, HANDLE *out,
      char *err, size_t err_len)
{
  SECURITY_ATTRIBUTES sa = { sizeof sa, NULL, TRUE };
  STARTUPINFOW si;
  PROCESS_INFORMATION pi;
  HANDLE rd = NULL, wr = NULL, nul;
  size_t i, len = 1;
  char *line;
  WCHAR *wline;
  BOOL ok;

  for (i = 0; argv[i] != NULL; i++)
    {
      len += 2 * strlen(argv[i]) + 3;
    }
  line = calloc(len, 1);
  if (line == NULL)
    {
      snprintf(err, err_len, "out of memory");
      return -1;
    }
  for (i = 0; argv[i] != NULL; i++)
    {
      append_argument(line, argv[i]);
    }
  wline = wide(line);
  free(line);
  if (wline == NULL || !CreatePipe(&rd, &wr, &sa, 0))
    {
      system_message(GetLastError(), err, err_len);
      free(wline);
      return -1;
    }
  SetHandleInformation(rd, HANDLE_FLAG_INHERIT, 0);
  nul = CreateFileW(L"NUL", GENERIC_READ | GENERIC_WRITE,
                    FILE_SHARE_READ | FILE_SHARE_WRITE, &sa, OPEN_EXISTING,
                    0, NULL);
  memset(&si, 0, sizeof si);
  si.cb = sizeof si;
  si.dwFlags = STARTF_USESTDHANDLES;
  si.hStdInput = nul;
  si.hStdOutput = wr;
  si.hStdError = log != NULL ? log : nul;
  ok = CreateProcessW(NULL, wline, NULL, NULL, TRUE, CREATE_NO_WINDOW, NULL,
                      NULL, &si, &pi);
  if (!ok)
    {
      system_message(GetLastError(), err, err_len);
    }
  free(wline);
  CloseHandle(wr);
  CloseHandle(nul);
  if (!ok)
    {
      CloseHandle(rd);
      return -1;
    }
  CloseHandle(pi.hThread);
  *process = pi.hProcess;
  *out = rd;
  return 0;
}

/* A file that is gone once closed. */
static HANDLE
temporary_file(void)
{
  SECURITY_ATTRIBUTES sa = { sizeof sa, NULL, TRUE };
  WCHAR dir[MAX_PATH], path[MAX_PATH];

  if (GetTempPathW(MAX_PATH, dir) == 0
      || GetTempFileNameW(dir, L"dct", 0, path) == 0)
    {
      return INVALID_HANDLE_VALUE;
    }
  return CreateFileW(path, GENERIC_READ | GENERIC_WRITE,
                     FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                     &sa, CREATE_ALWAYS,
                     FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_DELETE_ON_CLOSE, NULL);
}

static void
close_microphone(dc_ffmpeg *f)
{
  int i;

  waveInReset(f->wave);
  for (i = 0; i < NBUFFERS; i++)
    {
      waveInUnprepareHeader(f->wave, &f->hdr[i], sizeof f->hdr[i]);
    }
  waveInClose(f->wave);
  CloseHandle(f->event);
}

static dc_ffmpeg *
open_microphone(const char *device, char *err, size_t err_len)
{
  WAVEFORMATEX fmt = { WAVE_FORMAT_PCM, 1, DC_SAMPLE_RATE,
                       DC_SAMPLE_RATE * 2, 2, 16, 0 };
  UINT id = strcmp(device, "default") == 0 ? WAVE_MAPPER : (UINT)atoi(device);
  dc_ffmpeg *f = calloc(1, sizeof *f);
  MMRESULT rc;
  int i;

  if (f == NULL)
    {
      snprintf(err, err_len, "out of memory");
      return NULL;
    }
  f->event = CreateEventW(NULL, FALSE, FALSE, NULL);
  rc = waveInOpen(&f->wave, id, &fmt, (DWORD_PTR)f->event, 0, CALLBACK_EVENT);
  if (rc != MMSYSERR_NOERROR)
    {
      if (waveInGetErrorTextA(rc, err, (UINT)err_len) != MMSYSERR_NOERROR)
        {
          snprintf(err, err_len, "the microphone could not be opened");
        }
      CloseHandle(f->event);
      free(f);
      return NULL;
    }
  for (i = 0; i < NBUFFERS; i++)
    {
      f->hdr[i].lpData = (LPSTR)f->pcm[i];
      f->hdr[i].dwBufferLength = sizeof f->pcm[i];
      waveInPrepareHeader(f->wave, &f->hdr[i], sizeof f->hdr[i]);
      waveInAddBuffer(f->wave, &f->hdr[i], sizeof f->hdr[i]);
    }
  if (waveInStart(f->wave) != MMSYSERR_NOERROR)
    {
      snprintf(err, err_len, "the microphone could not be started");
      close_microphone(f);
      free(f);
      return NULL;
    }
  return f;
}

/* Waits until `max` samples are there, or the device has handed on all it
   had after a stop. */
static size_t
read_microphone(dc_ffmpeg *f, float *buf, size_t max)
{
  size_t have = 0;

  while (have < max)
    {
      WAVEHDR *h = &f->hdr[f->next];
      size_t n, i;

      if (f->stopped && !f->drained)
        {
          waveInReset(f->wave);
          f->drained = 1;
        }
      if (!(h->dwFlags & WHDR_DONE))
        {
          if (f->drained)
            {
              break;
            }
          /* A device that was unplugged delivers nothing any more. */
          if (WaitForSingleObject(f->event, 2000) == WAIT_TIMEOUT
              && !f->stopped)
            {
              break;
            }
          continue;
        }
      n = h->dwBytesRecorded / 2;
      for (i = f->used; i < n && have < max; i++)
        {
          buf[have++] = f->pcm[f->next][i] / 32768.0f;
        }
      f->used = i;
      if (i < n)
        {
          break;
        }
      f->used = 0;
      h->dwFlags &= ~WHDR_DONE;
      if (!f->drained)
        {
          waveInAddBuffer(f->wave, h, sizeof *h);
        }
      f->next = (f->next + 1) % NBUFFERS;
    }
  return have;
}

dc_ffmpeg *
dc_ffmpeg_open(const char *const *input_args, char *err, size_t err_len)
{
  static const char *const head[] = {
    "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error"
  };
  static const char *const tail[] = {
    "-vn", "-ac", "1", "-ar", "16000", "-f", "f32le", "-"
  };
  size_t nin = 0, nhead = sizeof head / sizeof *head;
  size_t ntail = sizeof tail / sizeof *tail, i, k = 0;
  const char **argv;
  dc_ffmpeg *f;
  int rc;

  if (input_args[0] != NULL && input_args[1] != NULL
      && strcmp(input_args[1], "wavein") == 0)
    {
      return open_microphone(input_args[3], err, err_len);
    }
  if (!dc_have_program("ffmpeg"))
    {
      snprintf(err, err_len, "ffmpeg is not installed");
      return NULL;
    }
  while (input_args[nin] != NULL)
    {
      nin++;
    }
  argv = calloc(nhead + nin + ntail + 1, sizeof *argv);
  f = calloc(1, sizeof *f);
  if (argv == NULL || f == NULL)
    {
      free(argv);
      free(f);
      snprintf(err, err_len, "out of memory");
      return NULL;
    }
  for (i = 0; i < nhead; i++)
    {
      argv[k++] = head[i];
    }
  for (i = 0; i < nin; i++)
    {
      argv[k++] = input_args[i];
    }
  for (i = 0; i < ntail; i++)
    {
      argv[k++] = tail[i];
    }
  f->log = temporary_file();
  if (f->log == INVALID_HANDLE_VALUE)
    {
      system_message(GetLastError(), err, err_len);
      free(argv);
      free(f);
      return NULL;
    }
  rc = spawn(argv, f->log, &f->process, &f->out, err, err_len);
  free(argv);
  if (rc != 0)
    {
      CloseHandle(f->log);
      free(f);
      return NULL;
    }
  return f;
}

size_t
dc_ffmpeg_read(dc_ffmpeg *f, float *buf, size_t max)
{
  unsigned char *out = (unsigned char *)buf;
  size_t want = max * sizeof(float), have;

  if (f == NULL || max == 0)
    {
      return 0;
    }
  if (f->wave != NULL)
    {
      return read_microphone(f, buf, max);
    }
  memcpy(out, f->rest, f->nrest);
  have = f->nrest;
  f->nrest = 0;
  while (have < sizeof(float) || have % sizeof(float) != 0)
    {
      DWORD n = 0;

      if (!ReadFile(f->out, out + have, (DWORD)(want - have), &n, NULL) || n == 0)
        {
          /* At the end a cut sample is dropped. */
          return have / sizeof(float);
        }
      have += n;
      if (have >= sizeof(float) && have % sizeof(float) != 0)
        {
          size_t whole = have - have % sizeof(float);

          f->nrest = have - whole;
          memcpy(f->rest, out + whole, f->nrest);
          have = whole;
          break;
        }
    }
  return have / sizeof(float);
}

void
dc_ffmpeg_stop(dc_ffmpeg *f)
{
  if (f == NULL || InterlockedExchange(&f->stopped, 1) != 0)
    {
      return;
    }
  if (f->wave != NULL)
    {
      SetEvent(f->event);
    }
  else
    {
      /* A program without a console cannot be interrupted; what it wrote
         so far stays in the pipe. */
      TerminateProcess(f->process, 0);
    }
}

int
dc_ffmpeg_close(dc_ffmpeg *f, char *err, size_t err_len)
{
  char text[4096], *line, *last = NULL, *save = NULL;
  DWORD status = 1, n = 0;
  LARGE_INTEGER size;
  int ok;

  if (f == NULL)
    {
      return -1;
    }
  if (f->wave != NULL)
    {
      ok = f->stopped != 0;
      close_microphone(f);
      free(f);
      if (ok)
        {
          return 0;
        }
      snprintf(err, err_len, "the microphone stopped delivering sound");
      return -1;
    }
  /* Whatever is still in the pipe is not wanted: closing it ends an
     ffmpeg that is still writing. */
  CloseHandle(f->out);
  if (WaitForSingleObject(f->process, 10000) == WAIT_TIMEOUT)
    {
      TerminateProcess(f->process, 1);
      WaitForSingleObject(f->process, INFINITE);
    }
  GetExitCodeProcess(f->process, &status);
  CloseHandle(f->process);
  ok = f->stopped || status == 0;
  if (GetFileSizeEx(f->log, &size))
    {
      LARGE_INTEGER from;

      from.QuadPart = size.QuadPart > (LONGLONG)sizeof text - 1
        ? size.QuadPart - (LONGLONG)(sizeof text - 1) : 0;
      SetFilePointerEx(f->log, from, NULL, FILE_BEGIN);
      ReadFile(f->log, text, sizeof text - 1, &n, NULL);
    }
  CloseHandle(f->log);
  free(f);
  if (ok)
    {
      return 0;
    }
  text[n] = '\0';
  for (line = strtok_s(text, "\r\n", &save); line != NULL;
       line = strtok_s(NULL, "\r\n", &save))
    {
      last = line;
    }
  snprintf(err, err_len, "%s", last ? last : "ffmpeg ended unexpectedly");
  return -1;
}

double
dc_media_duration(const char *path)
{
  const char *argv[] = {
    "ffprobe", "-v", "error", "-show_entries", "format=duration", "-of",
    "default=noprint_wrappers=1:nokey=1", path, NULL
  };
  char buf[64], err[256];
  HANDLE process, out;
  DWORD n = 0, have = 0, status = 1;

  if (!dc_have_program("ffprobe")
      || spawn(argv, NULL, &process, &out, err, sizeof err) != 0)
    {
      return -1;
    }
  while (have < sizeof buf - 1
         && ReadFile(out, buf + have, sizeof buf - 1 - have, &n, NULL) && n > 0)
    {
      have += n;
    }
  CloseHandle(out);
  WaitForSingleObject(process, INFINITE);
  GetExitCodeProcess(process, &status);
  CloseHandle(process);
  buf[have] = '\0';
  if (have == 0 || status != 0)
    {
      return -1;
    }
  return atof(buf) > 0 ? atof(buf) : -1;
}
