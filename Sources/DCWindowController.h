/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Dictate's window: the microphone button, what is happening, the
 * language, and the text.  Everything shown follows from one state
 * (DCDictationMachine) in one -render.
 */

#import <AppKit/AppKit.h>

@class DCVoiceCatalog;

@interface DCWindowController : NSWindowController

- (instancetype)initWithCatalog:(DCVoiceCatalog *)catalog;

/* The menu's actions. */
- (IBAction)toggleDictation:(id)sender;
- (IBAction)cancelOperation:(id)sender;
- (IBAction)transcribeFile:(id)sender;
- (IBAction)saveTextAs:(id)sender;
- (IBAction)copyAll:(id)sender;
- (IBAction)clearText:(id)sender;
- (IBAction)toggleCopyWhenDone:(id)sender;

/* Transcribes a file given by the system (opened with Dictate). */
- (BOOL)transcribeFileAtPath:(NSString *)path;

/* Stops listening and keeps the text, before the application ends. */
- (void)prepareToQuit;

/* The title of the dictation menu item for the current state. */
- (NSString *)dictationMenuTitle;

@end
