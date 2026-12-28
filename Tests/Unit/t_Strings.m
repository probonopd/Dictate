/* t_Strings.m - every text the sources look up is in the Localizable.strings
 * of each language, with the same keys in the same order, none unused, and
 * every placeholder of a key kept in its translation.  Headless.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <Foundation/Foundation.h>
#import "Testing.h"

static NSString * const kToolDescription = @"Translations of the window and menus";

/* The keys of NSLocalizedString(@"...") calls in the sources. */
static NSArray *
SourceKeys(void)
{
  NSMutableArray *keys = [NSMutableArray array];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *dir = @"../../Sources";

  for (NSString *name in [[fm contentsOfDirectoryAtPath:dir error:NULL]
                           sortedArrayUsingSelector:@selector(compare:)])
    {
      NSString *s;
      NSRange r;

      if (![[name pathExtension] isEqualToString:@"m"])
        {
          continue;
        }
      s = [NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:name]
                                    encoding:NSUTF8StringEncoding
                                       error:NULL];
      r = NSMakeRange(0, [s length]);
      while ((r = [s rangeOfString:@"NSLocalizedString(@\"" options:0 range:r]).location != NSNotFound)
        {
          NSUInteger start = NSMaxRange(r), i = start;
          NSString *raw, *key;

          while (i < [s length] && !([s characterAtIndex:i] == '"' && [s characterAtIndex:i - 1] != '\\'))
            {
              i++;
            }
          raw = [s substringWithRange:NSMakeRange(start, i - start)];
          /* The literal's escapes, read as a property list string. */
          key = [[NSString stringWithFormat:@"\"%@\"", raw] propertyList];
          if (key != nil && ![keys containsObject:key])
            {
              [keys addObject:key];
            }
          r = NSMakeRange(i, [s length] - i);
        }
    }
  return keys;
}

/* The keys of a strings file in the order they are written. */
static NSArray *
FileKeys(NSString *path)
{
  NSString *s = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
  NSMutableArray *keys = [NSMutableArray array];

  for (NSString *line in [s componentsSeparatedByString:@"\n"])
    {
      NSRange eq = [line rangeOfString:@"\" = \""];
      if ([line hasPrefix:@"\""] && eq.location != NSNotFound)
        {
          [keys addObject:[[line substringToIndex:eq.location + 1] propertyList]];
        }
    }
  return keys;
}

static NSArray *
Placeholders(NSString *s)
{
  NSMutableArray *found = [NSMutableArray array];
  NSUInteger i;

  for (i = 0; i + 1 < [s length]; i++)
    {
      if ([s characterAtIndex:i] == '%')
        {
          NSUInteger j = i + 1;
          while (j < [s length] && strchr("lu@d%", [s characterAtIndex:j]) != NULL
                 && [s characterAtIndex:j] == 'l')
            {
              j++;
            }
          if (j < [s length])
            {
              [found addObject:[s substringWithRange:NSMakeRange(i, j - i + 1)]];
            }
          i = j;
        }
    }
  return found;
}

int
main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSArray *source = SourceKeys();
  NSDictionary *catalog = [NSDictionary dictionaryWithContentsOfFile:@"../../Resources/Voices.plist"];
  NSMutableArray *expected = [NSMutableArray arrayWithArray:source];
  NSArray *english, *german;
  NSDictionary *de;
  NSMutableArray *untranslated = [NSMutableArray array];
  NSMutableArray *broken = [NSMutableArray array];

  printf("# %s\n", [kToolDescription UTF8String]);
  START_SET("the translations")

  PASS([source count] > 40, "the sources look up their texts");
  for (NSDictionary *l in [[catalog objectForKey:@"Languages"] allValues])
    {
      NSString *v = [l objectForKey:@"Variant"];
      if (v != nil && ![expected containsObject:v])
        {
          [expected addObject:v];
        }
    }

  english = FileKeys(@"../../English.lproj/Localizable.strings");
  german = FileKeys(@"../../German.lproj/Localizable.strings");
  PASS_EQUAL(german, english, "German has the keys of English in the same order");
  PASS_EQUAL([NSSet setWithArray:english], [NSSet setWithArray:expected],
             "the strings hold every text of the sources and the variants, and no other");
  PASS([english count] == [[NSSet setWithArray:english] count], "no key is written twice");

  de = [[NSString stringWithContentsOfFile:@"../../German.lproj/Localizable.strings"
                                  encoding:NSUTF8StringEncoding
                                     error:NULL] propertyListFromStringsFileFormat];
  for (NSString *k in source)
    {
      NSString *t = [de objectForKey:k];
      if ([t isEqualToString:k] && [k length] > 3 && ![k isEqualToString:@"Dictate"])
        {
          [untranslated addObject:k];
        }
      if (t != nil && ![Placeholders(t) isEqual:Placeholders(k)])
        {
          [broken addObject:k];
        }
    }
  PASS_EQUAL(broken, [NSArray array], "every translation keeps the placeholders of its key");
  PASS([untranslated count] <= 2, "German translates the texts");
  if ([untranslated count] > 2)
    {
      printf("# left as they are: %s\n", [[untranslated description] UTF8String]);
    }

  END_SET("the translations")
  [pool release];
  return 0;
}
