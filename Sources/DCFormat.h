/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Numbers as the window shows them.  Foundation only.
 */

#import <Foundation/Foundation.h>

/* A download size in megabytes of a million bytes, whole above ten
   ("33 MB", "2.6 MB", "0.7 MB"), with the given decimal separator. */
NSString *DCFormatMegabytes(unsigned long long bytes, NSString *decimalSeparator);

/* "12 of 33 MB" while downloading. */
NSString *DCFormatProgress(unsigned long long done, unsigned long long total,
                           NSString *format, NSString *decimalSeparator);

/* Elapsed time as a clock shows it: "0:07", "12:30", "1:02:03". */
NSString *DCFormatDuration(double seconds);
