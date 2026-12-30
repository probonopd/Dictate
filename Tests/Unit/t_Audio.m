/* t_Audio.m - sound through ffmpeg: a file decoded to 16 kHz mono, the
 * loudness meter, and the microphone class fed by ffmpeg's own test
 * source, stopped, cancelled and failing.  Headless; needs ffmpeg.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "DCPath.h"
#import "DCFFmpeg.h"
#import "DCMicrophone.h"

#include <math.h>

static NSString * const kToolDescription = @"Sound through ffmpeg and the microphone class";

static BOOL
WaitFor(volatile BOOL *flag, double seconds)
{
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:seconds];

  while (!*flag && [end timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                               beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
    }
  return *flag;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat:@"t_Audio-%d", [[NSProcessInfo processInfo] processIdentifier]]];
  NSString *wav = [dir stringByAppendingPathComponent:@"tone.wav"];
  float buf[48000];
  char err[256] = "";

  printf("# %s\n", [kToolDescription UTF8String]);
  if (!dc_have_program("ffmpeg") || !dc_have_program("ffprobe"))
    {
      printf("# SKIP: ffmpeg and ffprobe are needed\n");
      [arp release];
      return 0;
    }
  [[NSFileManager defaultManager] createDirectoryAtPath:dir
                            withIntermediateDirectories:YES attributes:nil error:NULL];

  START_SET("the loudness meter")
    float quiet[100], loud[100];
    for (int i = 0; i < 100; i++)
      {
        quiet[i] = (i % 2 ? 1 : -1) * 0.001f;
        loud[i] = (i % 2 ? 1 : -1) * 1.0f;
      }
    PASS(DCLevelOfSamples(quiet, 0) == 0, "nothing is silent");
    PASS(DCLevelOfSamples(quiet, 100) < 0.01, "-60 dB shows as nothing");
    PASS(DCLevelOfSamples(loud, 100) == 1, "full scale is full");
    for (int i = 0; i < 100; i++)
      {
        loud[i] *= 0.1f;
      }
    PASS(fabsf(DCLevelOfSamples(loud, 100) - 0.6f) < 0.01, "-20 dB is at 60 %% (%.3f)",
         DCLevelOfSamples(loud, 100));
  END_SET("the loudness meter")

  START_SET("a file")
    const char *make[] = { "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=1.5", NULL };
    dc_ffmpeg *f = dc_ffmpeg_open(make, err, sizeof err);
    size_t total = 0, n;
    double peak = 0;
    PASS(f != NULL, "ffmpeg starts (%s)", err);
    while ((n = dc_ffmpeg_read(f, buf, 1000)) > 0)
      {
        for (size_t i = 0; i < n; i++)
          {
            peak = fabs(buf[i]) > peak ? fabs(buf[i]) : peak;
          }
        total += n;
      }
    PASS(dc_ffmpeg_close(f, err, sizeof err) == 0, "and ends well");
    PASS(total >= 23900 && total <= 24100, "1.5 s are 24000 samples at 16 kHz (%zu)", total);
    PASS(peak > 0.05 && peak <= 1.0, "of a tone (peak %.3f)", peak);

    system([[NSString stringWithFormat:@"ffmpeg -nostdin -loglevel error -f lavfi -i sine=duration=2.25 -y \"%@\"", wav] UTF8String]);
    PASS(fabs(dc_media_duration(DCPath(wav)) - 2.25) < 0.05, "a file's duration");
    PASS(dc_media_duration("/nonexistent.wav") < 0, "a missing file has none");
    const char *missing[] = { "-i", "/nonexistent.wav", NULL };
    f = dc_ffmpeg_open(missing, err, sizeof err);
    PASS(f != NULL && dc_ffmpeg_read(f, buf, 100) == 0, "a missing file gives no sound");
    err[0] = '\0';
    PASS(dc_ffmpeg_close(f, err, sizeof err) == -1 && strlen(err) > 0,
         "and ffmpeg's reason (%s)", err);
  END_SET("a file")

  START_SET("the microphone class")
    __block size_t samples = 0;
    __block int levels = 0;
    __block BOOL ended = NO;
    __block NSString *reason = @"not called";
    NSArray *live = [NSArray arrayWithObjects:@"-re", @"-f", @"lavfi", @"-i",
                      @"sine=frequency=300:duration=5", nil];
    NSLock *lock = [[NSLock new] autorelease];
    DCMicrophone *mic;
    NSString *e = nil;
    NSDate *t0;

    mic = [[[DCMicrophone alloc] initWithInputArguments:live
      samples:^(NSData *d) { [lock lock]; samples += [d length] / sizeof(float); [lock unlock]; }
      level:^(float l) { if (l > 0.3) { levels++; } }
      ended:^(NSString *r) { reason = [r copy]; ended = YES; }] autorelease];
    t0 = [NSDate date];
    PASS([mic start:&e], "listening starts");
    WaitFor(&ended, 0.6);
    [mic stop];
    PASS(WaitFor(&ended, 5), "stopping ends it");
    PASS([t0 timeIntervalSinceNow] > -3, "soon, not when the sound would end");
    PASS(reason == nil, "without an error after a stop (%s)", [reason UTF8String]);
    /* ffmpeg sends half a second at once before it keeps to the clock. */
    PASS(samples >= 6400 && samples <= 32000, "what was heard until the stop arrives (%zu)", samples);
    PASS(levels >= 3, "the meter moved (%d)", levels);

    ended = NO;
    reason = @"not called";
    mic = [[[DCMicrophone alloc] initWithInputArguments:
             [NSArray arrayWithObjects:@"-f", @"lavfi", @"-i", @"sine=duration=0.3", nil]
      samples:^(NSData *d) { (void)d; }
      level:^(float l) { (void)l; }
      ended:^(NSString *r) { reason = [r copy]; ended = YES; }] autorelease];
    [mic start:&e];
    PASS(WaitFor(&ended, 5) && reason != nil, "an input that ends by itself is reported (%s)",
         [reason UTF8String]);

    ended = NO;
    mic = [[[DCMicrophone alloc] initWithInputArguments:
             [NSArray arrayWithObjects:@"-f", @"alsa", @"-i", @"no-such-device-here", nil]
      samples:^(NSData *d) { (void)d; }
      level:^(float l) { (void)l; }
      ended:^(NSString *r) { reason = [r copy]; ended = YES; }] autorelease];
    PASS([mic start:&e], "a missing device still starts ffmpeg");
    PASS(WaitFor(&ended, 5) && [reason length] > 0, "and its failure is reported (%s)",
         [reason UTF8String]);

    ended = NO;
    mic = [[[DCMicrophone alloc] initWithInputArguments:live
      samples:^(NSData *d) { (void)d; }
      level:^(float l) { (void)l; }
      ended:^(NSString *r) { (void)r; ended = YES; }] autorelease];
    [mic start:&e];
    WaitFor(&ended, 0.3);
    [mic cancel];
    PASS(!WaitFor(&ended, 1.5), "a cancelled microphone reports nothing");
  END_SET("the microphone class")

  [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];
  [arp release];
  return 0;
}
