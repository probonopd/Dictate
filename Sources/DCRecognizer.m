/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCRecognizer.h"
#import "DCThreads.h"
#import "DCFFmpeg.h"

#include <stdatomic.h>
#include <unistd.h>
#include "tinyasr.h"

/* The events TinyASR returns when nothing happened. */
static BOOL
HasEvents(const char *json)
{
  return json != NULL && strcmp(json, "[]") != 0 && json[0] != '\0';
}

static NSString *
StringOf(const char *s)
{
  return s ? [NSString stringWithUTF8String:s] : nil;
}

/* Threads for TinyASR's own pool: the cores, at most four, as the library
   measured no gain beyond its performance cores. */
static uint32_t
ThreadCount(void)
{
  long n = sysconf(_SC_NPROCESSORS_ONLN);

  if (n < 1)
    {
      return 1;
    }
  return n > 4 ? 4 : (uint32_t)n;
}

@implementation DCRecognizer
{
  NSOperationQueue *_queue;
  /* Touched only on the queue. */
  tinyasr_models *_models;
  tinyasr_session *_session;
  void (^_events)(NSString *json);
  atomic_int _cancelFile;
}

- (instancetype)init
{
  self = [super init];
  if (self != nil)
    {
      _queue = [NSOperationQueue new];
      [_queue setMaxConcurrentOperationCount:1];
      atomic_init(&_cancelFile, 0);
    }
  return self;
}

- (void)dealloc
{
  [_queue waitUntilAllOperationsAreFinished];
  tinyasr_session_free(_session);
  tinyasr_free(_models);
}

- (void)loadVoice:(NSString *)voicePath
         detector:(NSString *)detectorPath
       paragraphs:(NSString *)paragraphsPath
       completion:(void (^)(NSArray *languages, NSString *error))done
{
  NSString *voice = [voicePath copy];
  NSString *vad = [detectorPath copy];
  NSString *para = [paragraphsPath copy];
  void (^cb)(NSArray *, NSString *) = [done copy];

  [_queue addOperationWithBlock:^{
    char err[512] = "";
    NSMutableArray *langs = [NSMutableArray array];
    NSString *failure = nil;
    tinyasr_models *m;
    uint32_t i;

    tinyasr_session_free(self->_session);
    self->_session = NULL;
    tinyasr_free(self->_models);
    self->_models = NULL;
    m = tinyasr_load_file([voice fileSystemRepresentation],
                          [vad fileSystemRepresentation], err, sizeof err);
    if (m == NULL)
      {
        failure = StringOf(err);
      }
    else
      {
        /* Paragraphs are a nicety: a voice without them still works. */
        if (para != nil
            && !tinyasr_set_para_file(m, [para fileSystemRepresentation],
                                      err, sizeof err))
          {
            NSLog(@"Dictate: no paragraphs: %s", err);
          }
        tinyasr_set_threads(m, ThreadCount());
        for (i = 0; i < tinyasr_lang_count(m); i++)
          {
            [langs addObject:StringOf(tinyasr_lang(m, i))];
          }
        self->_models = m;
      }
    DCOnMain(^{ cb(failure ? nil : langs, failure); });
  }];
}

- (void)unloadVoice
{
  [_queue addOperationWithBlock:^{
    tinyasr_session_free(self->_session);
    self->_session = NULL;
    tinyasr_free(self->_models);
    self->_models = NULL;
  }];
}

- (void)startSessionWithLanguage:(NSString *)code
                          events:(void (^)(NSString *json))events
                      completion:(void (^)(NSString *error))done
{
  NSString *lang = [code copy];
  void (^ev)(NSString *) = [events copy];
  void (^cb)(NSString *) = [done copy];

  [_queue addOperationWithBlock:^{
    char err[512] = "no voice is loaded";
    NSString *failure = nil;

    tinyasr_session_free(self->_session);
    self->_session = NULL;
    self->_events = nil;
    if (self->_models != NULL)
      {
        self->_session = tinyasr_session_new(self->_models, [lang UTF8String],
                                             NULL, 0, 0, err, sizeof err);
      }
    if (self->_session == NULL)
      {
        failure = StringOf(err);
      }
    else
      {
        self->_events = ev;
      }
    DCOnMain(^{ cb(failure); });
  }];
}

- (void)pushSamples:(NSData *)samples
{
  NSData *copy = [samples copy];

  [_queue addOperationWithBlock:^{
    const char *json;
    NSString *s;
    void (^ev)(NSString *) = self->_events;

    if (self->_session == NULL)
      {
        return;
      }
    json = tinyasr_session_push(self->_session, [copy bytes],
                                [copy length] / sizeof(float));
    if (HasEvents(json) && ev != nil)
      {
        s = StringOf(json);
        DCOnMain(^{ ev(s); });
      }
  }];
}

- (void)finishSessionWithCompletion:(void (^)(NSString *json))done
{
  void (^cb)(NSString *) = [done copy];

  [_queue addOperationWithBlock:^{
    NSString *s = nil;

    if (self->_session != NULL)
      {
        const char *json = tinyasr_session_finish(self->_session);

        s = HasEvents(json) ? StringOf(json) : nil;
        tinyasr_session_free(self->_session);
        self->_session = NULL;
      }
    self->_events = nil;
    DCOnMain(^{ cb(s); });
  }];
}

- (void)cancelSession
{
  [_queue addOperationWithBlock:^{
    tinyasr_session_free(self->_session);
    self->_session = NULL;
    self->_events = nil;
  }];
}

- (void)transcribeFile:(NSString *)path
              language:(NSString *)code
                pieces:(void (^)(NSString *json, double fraction))pieces
            completion:(void (^)(NSString *error, BOOL cancelled))done
{
  NSString *file = [path copy];
  NSString *lang = [code copy];
  void (^pc)(NSString *, double) = [pieces copy];
  void (^cb)(NSString *, BOOL) = [done copy];

  atomic_store(&_cancelFile, 0);
  [_queue addOperationWithBlock:^{
    char err[512] = "no voice is loaded";
    const char *args[] = { "-i", [file fileSystemRepresentation], NULL };
    double duration = dc_media_duration([file fileSystemRepresentation]);
    NSString *failure = nil;
    BOOL cancelled = NO;
    tinyasr_file *tf = NULL;
    dc_ffmpeg *ff = NULL;
    float buf[DC_SAMPLE_RATE];
    double seconds = 0;
    size_t n;
    const char *json;

    if (self->_models != NULL)
      {
        tf = tinyasr_file_new(self->_models, [lang UTF8String], 0,
                              err, sizeof err);
      }
    if (tf != NULL)
      {
        ff = dc_ffmpeg_open(args, err, sizeof err);
      }
    if (tf == NULL || ff == NULL)
      {
        tinyasr_file_free(tf);
        failure = StringOf(err);
        DCOnMain(^{ cb(failure, NO); });
        return;
      }
    while ((n = dc_ffmpeg_read(ff, buf, DC_SAMPLE_RATE)) > 0)
      {
        if (atomic_load(&self->_cancelFile))
          {
            cancelled = YES;
            break;
          }
        tinyasr_file_push(tf, buf, n);
        seconds += (double)n / DC_SAMPLE_RATE;
        while ((json = tinyasr_file_next(tf)) != NULL)
          {
            NSString *s = StringOf(json);
            double frac = duration > 0 ? seconds / duration : 0;

            if (frac > 0.99)
              {
                frac = 0.99;
              }
            DCOnMain(^{ pc(s, frac); });
          }
      }
    if (dc_ffmpeg_close(ff, err, sizeof err) != 0 && !cancelled)
      {
        failure = StringOf(err);
      }
    if (!cancelled && failure == nil)
      {
        tinyasr_file_finish(tf);
        while ((json = tinyasr_file_next(tf)) != NULL)
          {
            NSString *s = StringOf(json);
            DCOnMain(^{ pc(s, 1.0); });
          }
        if (seconds == 0)
          {
            failure = @"the file holds no sound";
          }
      }
    tinyasr_file_free(tf);
    DCOnMain(^{ cb(failure, cancelled); });
  }];
}

- (void)cancelFile
{
  atomic_store(&_cancelFile, 1);
}

@end
