/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * What Dictate is doing, as one state, and the events that change it.
 * The window shows nothing that is not derived from the state, so a
 * button can never offer what the state does not allow.  Foundation only.
 */

#import <Foundation/Foundation.h>

typedef enum
{
  DCStateNeedsVoice = 0,  /* the chosen language's voice is not here */
  DCStateDownloading,     /* the voice is being downloaded */
  DCStateLoading,         /* the voice is being read into memory */
  DCStateReady,
  DCStateListening,       /* the microphone is open */
  DCStateFinishing,       /* the last words are being recognized */
  DCStateTranscribing,    /* an audio file is being recognized */
  DCStateCount
} DCState;

typedef enum
{
  DCEventVoiceMissing = 0,  /* the language chosen has no voice here */
  DCEventVoiceFound,        /* the language chosen has its voice here */
  DCEventUserDownload,
  DCEventUserCancel,
  DCEventDownloadDone,
  DCEventDownloadFailed,
  DCEventLoadDone,
  DCEventLoadFailed,
  DCEventUserToggle,        /* the microphone button, its menu item, Space */
  DCEventCaptureFailed,
  DCEventFinishDone,
  DCEventUserTranscribeFile,
  DCEventFileDone,
  DCEventFileFailed,
  DCEventCount
} DCEvent;

@interface DCDictationMachine : NSObject

@property (nonatomic, readonly) DCState state;

/* Moves to the state the event leads to.  Returns NO, changing nothing,
   for an event the state does not take. */
- (BOOL)handleEvent:(DCEvent)event;

/* The state the event leads to from `state`, or -1. */
+ (int)targetOfEvent:(DCEvent)event inState:(DCState)state;

+ (NSString *)nameOfState:(DCState)state;
+ (NSString *)nameOfEvent:(DCEvent)event;

/* What the window offers in a state. */
+ (BOOL)canToggleInState:(DCState)state;
+ (BOOL)canChooseLanguageInState:(DCState)state;
+ (BOOL)canEditTextInState:(DCState)state;
+ (BOOL)showsVoicePromptInState:(DCState)state;
+ (BOOL)canCancelInState:(DCState)state;
/* The microphone button also stops a file being transcribed. */
+ (BOOL)canPressButtonInState:(DCState)state;
+ (DCEvent)buttonEventInState:(DCState)state;

@end
