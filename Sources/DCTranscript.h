/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * The text of one dictation, built from the events TinyASR reports:
 * words that are final ("commit"), all of them again in paragraphs at the
 * end ("replace"), and the words still being heard ("partial"), which the
 * next partial or commit takes back.  Foundation only.
 */

#import <Foundation/Foundation.h>

@interface DCTranscript : NSObject

/* Applies the events of one JSON array as TinyASR returns it.  Returns NO
   when the text is not a JSON array; the transcript is then unchanged. */
- (BOOL)applyEventsJSON:(NSString *)json;
- (void)applyEvents:(NSArray *)events;

/* The words still being heard are dropped, as when the dictation ends. */
- (void)dropPartial;
- (void)reset;

/* Final words, then the words still being heard. */
- (NSString *)text;
/* How much of -text is final; the rest may still change. */
- (NSUInteger)finalLength;
- (BOOL)isEmpty;
/* Whether the first word is written without a space before it (Chinese,
   Khmer). */
- (BOOL)startsJoined;

@end

/* Whether text that starts with `firstJoined` needs a space when it is put
   right after `previous` (a character of the document, 0 at its start). */
BOOL DCNeedsSpaceAfter(unichar previous, BOOL firstJoined);

/* The text of TinyASR's file pieces ({"text","start","end"}) after
   `existing` text of the same transcription.  Pieces carry no join flag,
   so the language says whether sentences are separated by spaces. */
NSString *DCAppendPieces(NSString *existing, NSString *json, BOOL unspaced);

/* Whether a language writes its sentences without spaces between them
   (Chinese, Japanese, Cantonese). */
BOOL DCLanguageIsUnspaced(NSString *code);
