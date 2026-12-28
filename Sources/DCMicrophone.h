/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * The microphone while dictating: ffmpeg reads it, a thread of this class
 * hands each tenth of a second on, together with how loud it was.
 */

#import <Foundation/Foundation.h>

@interface DCMicrophone : NSObject

/* `inputArguments` are ffmpeg's arguments for the input, nil for the
   system's microphone.  `samples` is called on the reading thread with
   mono float samples at 16 kHz; `level` on the main thread with the loudness
   of the last tenth of a second, 0 (silence) to 1; `ended` on the main
   thread once all samples were handed on, with nil after -stop and the
   reason when the microphone ended by itself. */
- (instancetype)initWithInputArguments:(NSArray *)inputArguments
                               samples:(void (^)(NSData *samples))samples
                                 level:(void (^)(float level))level
                                 ended:(void (^)(NSString *error))ended;

/* NO, with the reason, when ffmpeg could not be started. */
- (BOOL)start:(NSString **)error;
/* Stops listening; what was heard until now is still handed on. */
- (void)stop;
/* Stops at once; `ended` is not called. */
- (void)cancel;

@end

/* The loudness of samples as the meter shows it: 0 at -50 dBFS and
   below, 1 at full scale. */
float DCLevelOfSamples(const float *samples, size_t count);
