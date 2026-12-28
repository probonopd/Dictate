/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCTranscript.h"

static NSArray *
JSONArray(NSString *json)
{
  NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
  id obj;

  if (data == nil)
    {
      return nil;
    }
  obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
  if (![obj isKindOfClass:[NSArray class]])
    {
      return nil;
    }
  return obj;
}

static BOOL
WordJoins(NSDictionary *word)
{
  return [[word objectForKey:@"join"] boolValue];
}

static NSString *
WordText(id word)
{
  NSString *t;

  if (![word isKindOfClass:[NSDictionary class]])
    {
      return nil;
    }
  t = [word objectForKey:@"text"];
  return [t isKindOfClass:[NSString class]] ? t : nil;
}

/* Appends the words to `out`: a space between two words unless the second
   joins or the first ended a line. */
static void
AppendWordsJoined(NSMutableString *out, NSArray *words, BOOL allJoin)
{
  for (id w in words)
    {
      NSString *t = WordText(w);

      if ([t length] == 0)
        {
          continue;
        }
      if ([out length] > 0 && !allJoin && !WordJoins(w)
          && ![out hasSuffix:@"\n"] && ![t hasPrefix:@"\n"])
        {
          [out appendString:@" "];
        }
      [out appendString:t];
    }
}

static void
AppendWords(NSMutableString *out, NSArray *words)
{
  AppendWordsJoined(out, words, NO);
}

static NSArray *
Words(id list)
{
  return [list isKindOfClass:[NSArray class]] ? list : [NSArray array];
}

@implementation DCTranscript
{
  NSMutableArray *_final;
  NSArray *_partial;
}

- (instancetype)init
{
  self = [super init];
  if (self != nil)
    {
      _final = [NSMutableArray array];
      _partial = [NSArray array];
    }
  return self;
}

- (BOOL)applyEventsJSON:(NSString *)json
{
  NSArray *events = JSONArray(json);

  if (events == nil)
    {
      return NO;
    }
  [self applyEvents:events];
  return YES;
}

- (void)applyEvents:(NSArray *)events
{
  for (id e in events)
    {
      NSString *type;

      if (![e isKindOfClass:[NSDictionary class]])
        {
          continue;
        }
      type = [e objectForKey:@"type"];
      if ([type isEqual:@"commit"])
        {
          [_final addObjectsFromArray:Words([e objectForKey:@"words"])];
          /* What was heard as partial is final now. */
          _partial = [NSArray array];
        }
      else if ([type isEqual:@"replace"])
        {
          [_final setArray:Words([e objectForKey:@"words"])];
          _partial = [NSArray array];
        }
      else if ([type isEqual:@"partial"])
        {
          _partial = [Words([e objectForKey:@"open"])
                       arrayByAddingObjectsFromArray:Words([e objectForKey:@"tail"])];
        }
    }
}

- (void)dropPartial
{
  _partial = [NSArray array];
}

- (void)reset
{
  [_final removeAllObjects];
  _partial = [NSArray array];
}

- (NSString *)text
{
  NSMutableString *out = [NSMutableString string];

  AppendWords(out, _final);
  AppendWords(out, _partial);
  return out;
}

- (NSUInteger)finalLength
{
  NSMutableString *out = [NSMutableString string];

  AppendWords(out, _final);
  return [out length];
}

- (BOOL)isEmpty
{
  return [[self text] length] == 0;
}

- (BOOL)startsJoined
{
  NSArray *all = [_final arrayByAddingObjectsFromArray:_partial];

  for (id w in all)
    {
      if ([WordText(w) length] > 0)
        {
          return WordJoins(w);
        }
    }
  return NO;
}

@end

BOOL
DCNeedsSpaceAfter(unichar previous, BOOL firstJoined)
{
  if (previous == 0 || firstJoined)
    {
      return NO;
    }
  return ![[NSCharacterSet whitespaceAndNewlineCharacterSet]
             characterIsMember:previous];
}

NSString *
DCAppendPieces(NSString *existing, NSString *json, BOOL unspaced)
{
  NSMutableString *out = [NSMutableString stringWithString:existing ? existing : @""];
  NSArray *pieces = JSONArray(json);

  /* A piece's text has no join flag: it is a sentence or more, so a space
     separates it from the previous one unless that ended a line. */
  AppendWordsJoined(out, pieces, unspaced);
  return out;
}

BOOL
DCLanguageIsUnspaced(NSString *code)
{
  return [code hasPrefix:@"zh"] || [code hasPrefix:@"ja"]
    || [code isEqualToString:@"yue"];
}
