/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCFormat.h"

#include <math.h>

static NSString *
Number(double mb, NSString *sep)
{
  NSString *s;

  if (mb >= 10)
    {
      return [NSString stringWithFormat:@"%.0f", mb];
    }
  s = [NSString stringWithFormat:@"%.1f", mb];
  return [s stringByReplacingOccurrencesOfString:@"." withString:sep ? sep : @"."];
}

NSString *
DCFormatMegabytes(unsigned long long bytes, NSString *decimalSeparator)
{
  double mb = (double)bytes / 1e6;

  /* Something is always shown as something. */
  if (bytes > 0 && mb < 0.1)
    {
      mb = 0.1;
    }
  return [NSString stringWithFormat:@"%@ MB", Number(mb, decimalSeparator)];
}

NSString *
DCFormatProgress(unsigned long long done, unsigned long long total,
                 NSString *format, NSString *decimalSeparator)
{
  double d = (double)(done > total ? total : done) / 1e6;
  double t = (double)total / 1e6;

  /* The part done is shown with the precision of the whole, so the
     numbers do not jump between "9.9" and "10". */
  NSString *ds = t >= 10 ? [NSString stringWithFormat:@"%.0f", floor(d)]
                         : Number(d, decimalSeparator);
  return [NSString stringWithFormat:format, ds, Number(t, decimalSeparator)];
}

NSString *
DCFormatDuration(double seconds)
{
  long s = seconds > 0 ? (long)seconds : 0;

  if (s >= 3600)
    {
      return [NSString stringWithFormat:@"%ld:%02ld:%02ld",
               s / 3600, (s / 60) % 60, s % 60];
    }
  return [NSString stringWithFormat:@"%ld:%02ld", s / 60, s % 60];
}
