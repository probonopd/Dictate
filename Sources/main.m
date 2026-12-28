/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <AppKit/AppKit.h>
#import "DCAppDelegate.h"

int
main(int argc, const char *argv[])
{
  (void)argc;
  (void)argv;
  @autoreleasepool
    {
      DCAppDelegate *delegate;

      [NSApplication sharedApplication];
      delegate = [DCAppDelegate new];
      [NSApp setDelegate:(id)delegate];
      [NSApp run];
    }
  return 0;
}
