/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Handing work between the main thread and the background.
 */

#import <Foundation/Foundation.h>

/* Runs `block` on the main thread, after what is already queued there. */
void DCOnMain(void (^block)(void));

/* Runs `block` on a new thread of its own. */
void DCDetach(void (^block)(void));
