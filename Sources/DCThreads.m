/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCThreads.h"

@interface DCBlockCall : NSObject
{
@public
  void (^_block)(void);
}
- (void)run;
- (void)runDetached:(id)unused;
@end

@implementation DCBlockCall

- (void)run
{
  _block();
}

- (void)runDetached:(id)unused
{
  (void)unused;
  @autoreleasepool
    {
      _block();
    }
}

@end

void
DCOnMain(void (^block)(void))
{
  DCBlockCall *call = [DCBlockCall new];

  call->_block = [block copy];
  [call performSelectorOnMainThread:@selector(run)
                         withObject:nil
                      waitUntilDone:NO];
}

void
DCDetach(void (^block)(void))
{
  DCBlockCall *call = [DCBlockCall new];

  call->_block = [block copy];
  [NSThread detachNewThreadSelector:@selector(runDetached:)
                           toTarget:call
                         withObject:nil];
}
