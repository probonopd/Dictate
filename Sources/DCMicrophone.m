/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCMicrophone.h"
#import "DCThreads.h"
#import "DCFFmpeg.h"

#include <math.h>
#include <stdatomic.h>

/* A tenth of a second: often enough for the meter to move smoothly and for
   the words to follow the voice closely. */
#define CHUNK (DC_SAMPLE_RATE / 10)

float
DCLevelOfSamples(const float *samples, size_t count)
{
  double sum = 0;
  double db;
  size_t i;

  if (count == 0)
    {
      return 0;
    }
  for (i = 0; i < count; i++)
    {
      sum += (double)samples[i] * samples[i];
    }
  if (sum <= 0)
    {
      return 0;
    }
  db = 10.0 * log10(sum / count);
  if (db <= -50.0)
    {
      return 0;
    }
  if (db >= 0)
    {
      return 1;
    }
  return (float)((db + 50.0) / 50.0);
}

@implementation DCMicrophone
{
  NSArray *_args;
  void (^_samples)(NSData *);
  void (^_level)(float);
  void (^_ended)(NSString *);
  dc_ffmpeg *_ffmpeg;
  atomic_int _cancelled;
  volatile BOOL _stoppedByUser;
  /* -stop may run while the reading thread ends ffmpeg. */
  NSLock *_lock;
}

- (instancetype)initWithInputArguments:(NSArray *)inputArguments
                               samples:(void (^)(NSData *samples))samples
                                 level:(void (^)(float level))level
                                 ended:(void (^)(NSString *error))ended
{
  self = [super init];
  if (self != nil)
    {
      _args = [inputArguments copy];
      _samples = [samples copy];
      _level = [level copy];
      _ended = [ended copy];
      atomic_init(&_cancelled, 0);
      _lock = [NSLock new];
    }
  return self;
}

- (BOOL)start:(NSString **)error
{
  char err[512] = "";
  const char **argv;
  NSUInteger i, n = [_args count];

  if (_args != nil)
    {
      argv = calloc(n + 1, sizeof *argv);
      for (i = 0; i < n; i++)
        {
          argv[i] = [[_args objectAtIndex:i] UTF8String];
        }
      _ffmpeg = dc_ffmpeg_open(argv, err, sizeof err);
      free(argv);
    }
  else
    {
      NSString *device = [[NSUserDefaults standardUserDefaults]
                           stringForKey:@"DCMicrophoneDevice"];
      _ffmpeg = dc_ffmpeg_open(dc_microphone_args([device UTF8String]),
                               err, sizeof err);
    }
  if (_ffmpeg == NULL)
    {
      if (error != NULL)
        {
          *error = [NSString stringWithUTF8String:err];
        }
      return NO;
    }
  [NSThread detachNewThreadSelector:@selector(readLoop:)
                           toTarget:self
                         withObject:nil];
  return YES;
}

- (void)readLoop:(id)unused
{
  float buf[CHUNK];
  size_t n;
  char err[512] = "";
  NSString *failure = nil;
  int status;
  void (^level)(float) = _level;
  void (^ended)(NSString *) = _ended;

  (void)unused;
  @autoreleasepool
    {
      /* Reads whole tenths: the loop waits until a chunk is full. */
      while ((n = dc_ffmpeg_read(_ffmpeg, buf, CHUNK)) > 0)
        {
          float l;

          if (atomic_load(&_cancelled))
            {
              continue;
            }
          _samples([NSData dataWithBytes:buf length:n * sizeof(float)]);
          l = DCLevelOfSamples(buf, n);
          DCOnMain(^{ level(l); });
        }
      [_lock lock];
      status = dc_ffmpeg_close(_ffmpeg, err, sizeof err);
      _ffmpeg = NULL;
      [_lock unlock];
      if (status != 0)
        {
          failure = [NSString stringWithUTF8String:err];
        }
      else if (!_stoppedByUser)
        {
          failure = @"the sound input ended";
        }
      if (!atomic_load(&_cancelled))
        {
          DCOnMain(^{ ended(failure); });
        }
    }
}

- (void)stop
{
  [_lock lock];
  _stoppedByUser = YES;
  dc_ffmpeg_stop(_ffmpeg);
  [_lock unlock];
}

- (void)cancel
{
  atomic_store(&_cancelled, 1);
  [self stop];
}

@end
