/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <Foundation/Foundation.h>

/* A path for the C functions.  On Windows -fileSystemRepresentation is
   UTF-16, while the C code takes UTF-8 (the application's manifest makes
   that the C runtime's code page). */
static inline const char *
DCPath(NSString *path)
{
#ifdef _WIN32
  return [path UTF8String];
#else
  return [path fileSystemRepresentation];
#endif
}
