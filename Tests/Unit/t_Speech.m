/* t_Speech.m - recognition with TinyASR: a voice loaded and refused, a
 * spoken file transcribed and cancelled, and live dictation from the
 * microphone class, where words appear before the end.  The sentences are
 * spoken by flite.  Needs DICTATE_TEST_VOICES, a folder with en-ru-uk.tzf
 * and silero_vad.onnx (tinypar.tpar if present); says SKIP without them.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "DCFFmpeg.h"
#import "DCMicrophone.h"
#import "DCRecognizer.h"
#import "DCTranscript.h"

static NSString * const kToolDescription = @"Recognizing spoken English with TinyASR";

static NSString * const kSentence =
  @"The weather is lovely today. Please send the report to the office tomorrow morning.";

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

/* How many of the sentence's key words the text holds. */
static int
KeyWords(NSString *text)
{
  NSArray *words = [NSArray arrayWithObjects:@"weather", @"lovely", @"today",
    @"send", @"report", @"office", @"tomorrow", @"morning", nil];
  NSString *lower = [text lowercaseString];
  int n = 0;

  for (NSString *w in words)
    {
      if ([lower rangeOfString:w].location != NSNotFound)
        {
          n++;
        }
    }
  return n;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSString *voices = [[[NSProcessInfo processInfo] environment] objectForKey:@"DICTATE_TEST_VOICES"];
  NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat:@"t_Speech-%d", [[NSProcessInfo processInfo] processIdentifier]]];
  NSString *wav = [dir stringByAppendingPathComponent:@"speech.wav"];
  NSString *voice = [voices stringByAppendingPathComponent:@"en-ru-uk.tzf"];
  NSString *vad = [voices stringByAppendingPathComponent:@"silero_vad.onnx"];
  NSString *para = [voices stringByAppendingPathComponent:@"tinypar.tpar"];
  NSFileManager *fm = [NSFileManager defaultManager];
  DCRecognizer *rec;

  printf("# %s\n", [kToolDescription UTF8String]);
  if (voices == nil || ![fm fileExistsAtPath:voice] || ![fm fileExistsAtPath:vad]
      || !dc_have_program("flite") || !dc_have_program("ffmpeg"))
    {
      printf("# SKIP: needs DICTATE_TEST_VOICES with en-ru-uk.tzf and silero_vad.onnx, flite and ffmpeg\n");
      [arp release];
      return 0;
    }
  if (![fm fileExistsAtPath:para])
    {
      para = nil;
    }
  [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
  system([[NSString stringWithFormat:@"flite -t '%@' -o '%@'", kSentence, wav] UTF8String]);
  rec = [[DCRecognizer new] autorelease];

  START_SET("loading a voice")
    __block BOOL done = NO;
    __block NSArray *langs = nil;
    __block NSString *error = @"not called";
    [rec loadVoice:@"/nonexistent.tzf" detector:vad paragraphs:nil
        completion:^(NSArray *l, NSString *e) { langs = [l copy]; error = [e copy]; done = YES; }];
    PASS(WaitFor(&done, 30) && langs == nil && [error length] > 0,
         "a missing voice is refused (%s)", [error UTF8String]);
    done = NO;
    [rec loadVoice:vad detector:vad paragraphs:nil
        completion:^(NSArray *l, NSString *e) { langs = [l copy]; error = [e copy]; done = YES; }];
    PASS(WaitFor(&done, 30) && langs == nil && [error length] > 0,
         "so is a file that is no voice (%s)", [error UTF8String]);
    done = NO;
    [rec loadVoice:voice detector:vad paragraphs:para
        completion:^(NSArray *l, NSString *e) { langs = [l copy]; error = [e copy]; done = YES; }];
    PASS(WaitFor(&done, 60) && error == nil, "the voice is loaded (%s)", [error UTF8String]);
    PASS(([langs isEqual:[NSArray arrayWithObjects:@"en", @"ru", @"uk", nil]]),
         "it holds English, Russian and Ukrainian");
  END_SET("loading a voice")

  START_SET("a file")
    __block BOOL done = NO, cancelled = YES;
    __block NSString *error = @"not called", *text = @"";
    __block double lastFraction = 0;
    __block int pieces = 0;
    NSDate *t0 = [NSDate date];
    [rec transcribeFile:wav language:@"en"
      pieces:^(NSString *json, double f) { text = [DCAppendPieces(text, json, NO) copy]; lastFraction = f; pieces++; }
      completion:^(NSString *e, BOOL c) { error = [e copy]; cancelled = c; done = YES; }];
    PASS(WaitFor(&done, 120), "the file is transcribed");
    printf("# %.1f s for the file: %s\n", -[t0 timeIntervalSinceNow], [text UTF8String]);
    PASS(error == nil && !cancelled, "without an error (%s)", [error UTF8String]);
    PASS(KeyWords(text) >= 6, "into the words spoken (%d of 8)", KeyWords(text));
    PASS(lastFraction == 1.0, "progress reaches the end");
    PASS(pieces >= 1, "in pieces");

    done = NO;
    [rec transcribeFile:@"/nonexistent.wav" language:@"en"
      pieces:^(NSString *json, double f) { (void)json; (void)f; }
      completion:^(NSString *e, BOOL c) { error = [e copy]; cancelled = c; done = YES; }];
    PASS(WaitFor(&done, 30) && error != nil, "a missing file is reported (%s)", [error UTF8String]);

    done = NO;
    [rec transcribeFile:wav language:@"xx"
      pieces:^(NSString *json, double f) { (void)json; (void)f; }
      completion:^(NSString *e, BOOL c) { error = [e copy]; cancelled = c; done = YES; }];
    PASS(WaitFor(&done, 30) && error != nil, "a language the voice lacks is refused (%s)", [error UTF8String]);

    done = NO;
    [rec transcribeFile:wav language:@"en"
      pieces:^(NSString *json, double f) { (void)json; (void)f; }
      completion:^(NSString *e, BOOL c) { error = [e copy]; cancelled = c; done = YES; }];
    [rec cancelFile];
    PASS(WaitFor(&done, 30) && cancelled, "a transcription can be cancelled");
  END_SET("a file")

  START_SET("live dictation")
    __block BOOL started = NO, ended = NO, finished = NO;
    __block NSString *error = @"not called";
    __block int updates = 0;
    __block BOOL wordsBeforeEnd = NO;
    DCTranscript *t = [[DCTranscript new] autorelease];
    DCMicrophone *mic;
    NSString *e = nil;

    [rec startSessionWithLanguage:@"xx"
      events:^(NSString *json) { (void)json; }
      completion:^(NSString *err) { error = [err copy]; started = YES; }];
    PASS(WaitFor(&started, 30) && error != nil, "a language the voice lacks is refused (%s)", [error UTF8String]);
    started = NO;
    [rec startSessionWithLanguage:@"en"
      events:^(NSString *json) { [t applyEventsJSON:json]; updates++; if (!ended && ![t isEmpty]) { wordsBeforeEnd = YES; } }
      completion:^(NSString *err) { error = [err copy]; started = YES; }];
    PASS(WaitFor(&started, 30) && error == nil, "a session starts (%s)", [error UTF8String]);
    mic = [[[DCMicrophone alloc] initWithInputArguments:
             [NSArray arrayWithObjects:@"-re", @"-i", wav, nil]
      samples:^(NSData *d) { [rec pushSamples:d]; }
      level:^(float l) { (void)l; }
      ended:^(NSString *r) { (void)r; ended = YES; }] autorelease];
    PASS([mic start:&e], "the spoken file plays as a microphone");
    WaitFor(&ended, 60);
    [rec finishSessionWithCompletion:^(NSString *json) { if (json) { [t applyEventsJSON:json]; } [t dropPartial]; finished = YES; }];
    PASS(WaitFor(&finished, 60), "the dictation finishes");
    printf("# live: %s\n", [[t text] UTF8String]);
    PASS(updates >= 2, "words arrived while speaking (%d updates)", updates);
    PASS(wordsBeforeEnd, "the first words showed before the end");
    PASS(KeyWords([t text]) >= 6, "the text holds the words spoken (%d of 8)", KeyWords([t text]));
    PASS([t finalLength] == [[t text] length], "and all of it is final");
  END_SET("live dictation")

  [fm removeItemAtPath:dir error:NULL];
  [arp release];
  return 0;
}
