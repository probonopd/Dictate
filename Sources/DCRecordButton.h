/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * The round microphone button.  It shows a microphone while it would
 * start, a stop square while it would stop, and around it a ring that
 * glows with the loudness of the voice while listening.
 */

#import <AppKit/AppKit.h>

@interface DCRecordButton : NSButton

/* Shows the stop square instead of the microphone. */
@property (nonatomic) BOOL showsStop;
/* Shows the glowing ring (listening). */
@property (nonatomic) BOOL showsLevel;
/* 0 to 1; follows the voice smoothly. */
@property (nonatomic) float level;

@end
