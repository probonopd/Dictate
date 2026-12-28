/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * What the window shows instead of the text while the chosen language's
 * voice is not on the computer: what it is, how large, a Download button,
 * and while downloading the progress with a Cancel button.
 */

#import <AppKit/AppKit.h>

@interface DCVoicePromptView : NSView

- (void)setTitle:(NSString *)title message:(NSString *)message;
/* Shown in red under the message; nil for none. */
- (void)setError:(NSString *)error;
/* Switches between the Download button and the progress. */
- (void)setDownloading:(BOOL)downloading;
/* 0 to 1, with the text beside the bar ("12 of 33 MB"). */
- (void)setProgress:(double)fraction text:(NSString *)text;

@property (nonatomic, weak) id target;
@property (nonatomic) SEL downloadAction;
@property (nonatomic) SEL cancelAction;

- (NSButton *)downloadButton;

@end
