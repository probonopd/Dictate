/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCDictationMachine.h"

#define X (-1)

/* Rows are states, columns events, in the order of the enums. */
static const int kTable[DCStateCount][DCEventCount] = {
  /*                 Missing             Found           Download            Cancel              DlDone          DlFailed            LoadDone        LoadFailed          Toggle              CaptFailed      FinishDone      File                FileDone        FileFailed */
  /* NeedsVoice */ { DCStateNeedsVoice, DCStateLoading, DCStateDownloading, X,                  X,              X,                  X,              X,                  X,                  X,              X,              X,                  X,              X },
  /* Downloading*/ { X,                 X,              X,                  DCStateNeedsVoice,  DCStateLoading, DCStateNeedsVoice,  X,              X,                  X,                  X,              X,              X,                  X,              X },
  /* Loading    */ { DCStateNeedsVoice, DCStateLoading, X,                  X,                  X,              X,                  DCStateReady,   DCStateNeedsVoice,  X,                  X,              X,              X,                  X,              X },
  /* Ready      */ { DCStateNeedsVoice, DCStateLoading, X,                  X,                  X,              X,                  X,              X,                  DCStateListening,   X,              X,              DCStateTranscribing, X,             X },
  /* Listening  */ { X,                 X,              X,                  DCStateReady,       X,              X,                  X,              X,                  DCStateFinishing,   DCStateReady,   X,              X,                  X,              X },
  /* Finishing  */ { X,                 X,              X,                  X,                  X,              X,                  X,              X,                  X,                  X,              DCStateReady,   X,                  X,              X },
  /* Transcribe */ { X,                 X,              X,                  DCStateReady,       X,              X,                  X,              X,                  X,                  X,              X,              X,                  DCStateReady,   DCStateReady },
};

#undef X

@implementation DCDictationMachine

- (instancetype)init
{
  self = [super init];
  if (self != nil)
    {
      _state = DCStateNeedsVoice;
    }
  return self;
}

+ (int)targetOfEvent:(DCEvent)event inState:(DCState)state
{
  if ((int)state < 0 || state >= DCStateCount
      || (int)event < 0 || event >= DCEventCount)
    {
      return -1;
    }
  return kTable[state][event];
}

- (BOOL)handleEvent:(DCEvent)event
{
  int target = [[self class] targetOfEvent:event inState:_state];

  if (target < 0)
    {
      return NO;
    }
  _state = (DCState)target;
  return YES;
}

+ (NSString *)nameOfState:(DCState)state
{
  static NSString *names[DCStateCount] = {
    @"NeedsVoice", @"Downloading", @"Loading", @"Ready", @"Listening",
    @"Finishing", @"Transcribing"
  };
  return state < DCStateCount ? names[state] : @"?";
}

+ (NSString *)nameOfEvent:(DCEvent)event
{
  static NSString *names[DCEventCount] = {
    @"VoiceMissing", @"VoiceFound", @"UserDownload", @"UserCancel",
    @"DownloadDone", @"DownloadFailed", @"LoadDone", @"LoadFailed",
    @"UserToggle", @"CaptureFailed", @"FinishDone", @"UserTranscribeFile",
    @"FileDone", @"FileFailed"
  };
  return event < DCEventCount ? names[event] : @"?";
}

+ (BOOL)canToggleInState:(DCState)state
{
  return state == DCStateReady || state == DCStateListening;
}

+ (BOOL)canChooseLanguageInState:(DCState)state
{
  return state == DCStateNeedsVoice || state == DCStateLoading
    || state == DCStateReady;
}

+ (BOOL)canEditTextInState:(DCState)state
{
  return state != DCStateListening && state != DCStateFinishing
    && state != DCStateTranscribing;
}

+ (BOOL)showsVoicePromptInState:(DCState)state
{
  return state == DCStateNeedsVoice || state == DCStateDownloading;
}

+ (BOOL)canCancelInState:(DCState)state
{
  return state == DCStateDownloading || state == DCStateListening
    || state == DCStateTranscribing;
}

+ (BOOL)canPressButtonInState:(DCState)state
{
  return [self canToggleInState:state] || state == DCStateTranscribing;
}

+ (DCEvent)buttonEventInState:(DCState)state
{
  return state == DCStateTranscribing ? DCEventUserCancel : DCEventUserToggle;
}

@end
