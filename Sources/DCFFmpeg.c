/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#include "DCFFmpeg.h"

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

struct dc_ffmpeg
{
  pid_t pid;
  int fd;
  FILE *log;              /* ffmpeg's messages, read when it ends */
  unsigned char rest[4];  /* a sample cut by a short read */
  size_t nrest;
  int stopped;
};

int
dc_have_program(const char *name)
{
  const char *path = getenv("PATH");
  char buf[4096];

  if (path == NULL)
    {
      path = "/usr/local/bin:/usr/bin:/bin";
    }
  while (*path != '\0')
    {
      const char *end = strchr(path, ':');
      size_t len = end ? (size_t)(end - path) : strlen(path);

      if (len > 0 && len + strlen(name) + 2 < sizeof buf)
        {
          memcpy(buf, path, len);
          buf[len] = '/';
          strcpy(buf + len + 1, name);
          if (access(buf, X_OK) == 0)
            {
              return 1;
            }
        }
      if (end == NULL)
        {
          break;
        }
      path = end + 1;
    }
  return 0;
}

const char *const *
dc_microphone_args(const char *device)
{
  static const char *args[8];
  int i = 0;

#if defined(__OpenBSD__)
  args[i++] = "-f";
  args[i++] = "sndio";
  args[i++] = "-i";
  args[i++] = device ? device : "default";
#elif defined(__FreeBSD__) || defined(__NetBSD__) || defined(__DragonFly__)
  args[i++] = "-f";
  args[i++] = "oss";
  args[i++] = "-i";
  args[i++] = device ? device : "/dev/dsp";
#else
  args[i++] = "-f";
  args[i++] = "alsa";
  args[i++] = "-i";
  args[i++] = device ? device : "default";
#endif
  args[i] = NULL;
  return args;
}

/* The BSDs ship no WAV player that works with all of their sound systems,
   while ffmpeg is there anyway because capturing needs it. */
const char *const *
dc_player_args(const char *path)
{
  static const char *args[10];
  int i = 0;

#if defined(__OpenBSD__) || defined(__FreeBSD__) || defined(__NetBSD__) \
  || defined(__DragonFly__)
  args[i++] = "ffmpeg";
  args[i++] = "-hide_banner";
  args[i++] = "-loglevel";
  args[i++] = "error";
  args[i++] = "-i";
  args[i++] = path;
  args[i++] = "-f";
#if defined(__OpenBSD__)
  args[i++] = "sndio";
  args[i++] = "default";
#else
  args[i++] = "oss";
  args[i++] = "/dev/dsp";
#endif
#else
  args[i++] = "aplay";
  args[i++] = "-q";
  args[i++] = path;
#endif
  args[i] = NULL;
  return args;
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
  int pfd[2];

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
  argv[k] = NULL;
  f->log = tmpfile();
  if (f->log == NULL || pipe(pfd) != 0)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      if (f->log != NULL)
        {
          fclose(f->log);
        }
      free(argv);
      free(f);
      return NULL;
    }
  fcntl(pfd[0], F_SETFD, FD_CLOEXEC);
  f->pid = fork();
  if (f->pid < 0)
    {
      snprintf(err, err_len, "%s", strerror(errno));
      close(pfd[0]);
      close(pfd[1]);
      fclose(f->log);
      free(argv);
      free(f);
      return NULL;
    }
  if (f->pid == 0)
    {
      int devnull = open("/dev/null", O_RDONLY);

      if (devnull >= 0)
        {
          dup2(devnull, STDIN_FILENO);
        }
      dup2(pfd[1], STDOUT_FILENO);
      dup2(fileno(f->log), STDERR_FILENO);
      close(pfd[1]);
      /* The program waits for its own SIGINT to flush; a handler the
         application ignores it with must not be inherited. */
      signal(SIGINT, SIG_DFL);
      signal(SIGPIPE, SIG_DFL);
      execvp("ffmpeg", (char *const *)argv);
      _exit(127);
    }
  close(pfd[1]);
  free(argv);
  f->fd = pfd[0];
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
  memcpy(out, f->rest, f->nrest);
  have = f->nrest;
  f->nrest = 0;
  while (have < sizeof(float) || have % sizeof(float) != 0)
    {
      ssize_t n = read(f->fd, out + have, want - have);

      if (n < 0 && errno == EINTR)
        {
          continue;
        }
      if (n <= 0)
        {
          /* At the end a cut sample is dropped. */
          return have / sizeof(float);
        }
      have += (size_t)n;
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
  if (f != NULL && !f->stopped)
    {
      f->stopped = 1;
      kill(f->pid, SIGINT);
    }
}

int
dc_ffmpeg_close(dc_ffmpeg *f, char *err, size_t err_len)
{
  char line[512] = "", last[512] = "";
  int status = 0, ok;

  if (f == NULL)
    {
      return -1;
    }
  /* Whatever is still in the pipe is not wanted: closing it ends an
     ffmpeg that is still writing. */
  close(f->fd);
  if (!f->stopped)
    {
      kill(f->pid, SIGTERM);
    }
  while (waitpid(f->pid, &status, 0) < 0 && errno == EINTR)
    {
    }
  ok = f->stopped
    || (WIFEXITED(status) && WEXITSTATUS(status) == 0)
    || (WIFSIGNALED(status) && WTERMSIG(status) == SIGPIPE);
  rewind(f->log);
  while (fgets(line, sizeof line, f->log) != NULL)
    {
      if (line[0] != '\n')
        {
          strcpy(last, line);
        }
    }
  fclose(f->log);
  free(f);
  if (ok)
    {
      return 0;
    }
  last[strcspn(last, "\n")] = '\0';
  snprintf(err, err_len, "%s", last[0] ? last : "ffmpeg ended unexpectedly");
  return -1;
}

double
dc_media_duration(const char *path)
{
  char buf[64];
  ssize_t n;
  size_t have = 0;
  int pfd[2], status;
  pid_t pid;

  if (!dc_have_program("ffprobe") || pipe(pfd) != 0)
    {
      return -1;
    }
  pid = fork();
  if (pid < 0)
    {
      close(pfd[0]);
      close(pfd[1]);
      return -1;
    }
  if (pid == 0)
    {
      int devnull = open("/dev/null", O_RDWR);

      dup2(pfd[1], STDOUT_FILENO);
      if (devnull >= 0)
        {
          dup2(devnull, STDIN_FILENO);
          dup2(devnull, STDERR_FILENO);
        }
      close(pfd[0]);
      execlp("ffprobe", "ffprobe", "-v", "error", "-show_entries",
             "format=duration", "-of", "default=noprint_wrappers=1:nokey=1",
             path, (char *)NULL);
      _exit(127);
    }
  close(pfd[1]);
  while (have < sizeof buf - 1
         && ((n = read(pfd[0], buf + have, sizeof buf - 1 - have)) > 0
             || (n < 0 && errno == EINTR)))
    {
      if (n > 0)
        {
          have += (size_t)n;
        }
    }
  close(pfd[0]);
  while (waitpid(pid, &status, 0) < 0 && errno == EINTR)
    {
    }
  buf[have] = '\0';
  if (have == 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0)
    {
      return -1;
    }
  return atof(buf) > 0 ? atof(buf) : -1;
}
