/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Speech recognition with TinyASR.  Everything TinyASR does runs on one
 * background queue in the order it was asked for; every completion is
 * called on the main thread.  A voice is loaded once and serves both live
 * dictation and files.
 */

#import <Foundation/Foundation.h>

@interface DCRecognizer : NSObject

/* Reads a voice (.tzf) with the speech detector (.onnx) and, when not nil,
   the paragraph model (.tpar).  `done` gets the languages the voice holds,
   or an error. */
- (void)loadVoice:(NSString *)voicePath
         detector:(NSString *)detectorPath
       paragraphs:(NSString *)paragraphsPath
       completion:(void (^)(NSArray *languages, NSString *error))done;
- (void)unloadVoice;

/* Live dictation.  `events` gets each non-empty JSON array of events. */
- (void)startSessionWithLanguage:(NSString *)code
                          events:(void (^)(NSString *json))events
                      completion:(void (^)(NSString *error))done;
/* Samples are mono float at 16 kHz; may be called from any thread. */
- (void)pushSamples:(NSData *)samples;
/* `done` gets the last events, after all pushed samples. */
- (void)finishSessionWithCompletion:(void (^)(NSString *json))done;
- (void)cancelSession;

/* A file, decoded by ffmpeg.  `pieces` gets each JSON array of recognized
   pieces with the fraction of the file done so far. */
- (void)transcribeFile:(NSString *)path
              language:(NSString *)code
                pieces:(void (^)(NSString *json, double fraction))pieces
            completion:(void (^)(NSString *error, BOOL cancelled))done;
/* May be called from any thread. */
- (void)cancelFile;

@end
