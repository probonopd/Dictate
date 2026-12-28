/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCVoiceCatalog.h"

@interface DCLanguage ()
- (instancetype)initWithCode:(NSString *)code entry:(NSDictionary *)entry;
@end

@implementation DCLanguage

- (instancetype)initWithCode:(NSString *)code entry:(NSDictionary *)entry
{
  self = [super init];
  if (self != nil)
    {
      _code = [code copy];
      _englishName = [[entry objectForKey:@"Name"] copy];
      _variant = [[entry objectForKey:@"Variant"] copy];
      _pack = [[entry objectForKey:@"Pack"] copy];
    }
  return self;
}

- (NSString *)baseCode
{
  NSCharacterSet *cut = [NSCharacterSet characterSetWithCharactersInString:@"-_"];
  NSRange r = [_code rangeOfCharacterFromSet:cut];

  if (r.location == NSNotFound)
    {
      return _code;
    }
  return [_code substringToIndex:r.location];
}

@end

@interface DCVoicePack ()
- (instancetype)initWithName:(NSString *)name entry:(NSDictionary *)entry;
@end

@implementation DCVoicePack

- (instancetype)initWithName:(NSString *)name entry:(NSDictionary *)entry
{
  self = [super init];
  if (self != nil)
    {
      _name = [name copy];
      _file = [[entry objectForKey:@"File"] copy];
      _bytes = (unsigned long long)[[entry objectForKey:@"Bytes"] longLongValue];
      _sha256 = [[[entry objectForKey:@"SHA256"] lowercaseString] copy];
    }
  return self;
}

- (NSString *)installedName
{
  NSString *last = [_file lastPathComponent];

  if ([[last pathExtension] isEqualToString:@"gz"])
    {
      return [last stringByDeletingPathExtension];
    }
  return last;
}

@end

@implementation DCVoiceCatalog
{
  NSDictionary *_languages;
  NSArray *_sortedLanguages;
  NSDictionary *_packs;
  NSArray *_support;
  NSString *_baseURL;
  NSString *_revision;
}

+ (instancetype)catalogWithContentsOfFile:(NSString *)path
{
  NSDictionary *plist = [NSDictionary dictionaryWithContentsOfFile:path];

  if (plist == nil)
    {
      return nil;
    }
  return [[self alloc] initWithPropertyList:plist];
}

- (instancetype)initWithPropertyList:(NSDictionary *)plist
{
  NSMutableDictionary *langs = [NSMutableDictionary dictionary];
  NSMutableDictionary *packs = [NSMutableDictionary dictionary];
  NSMutableArray *support = [NSMutableArray array];
  NSDictionary *d;

  self = [super init];
  if (self == nil)
    {
      return nil;
    }
  d = [plist objectForKey:@"Packs"];
  for (NSString *name in d)
    {
      [packs setObject:[[DCVoicePack alloc] initWithName:name
                                                    entry:[d objectForKey:name]]
                forKey:name];
    }
  d = [plist objectForKey:@"Languages"];
  for (NSString *code in d)
    {
      DCLanguage *l = [[DCLanguage alloc] initWithCode:code
                                                 entry:[d objectForKey:code]];
      /* A language whose voice is missing could never be used. */
      if ([packs objectForKey:[l pack]] != nil)
        {
          [langs setObject:l forKey:code];
        }
    }
  d = [plist objectForKey:@"Support"];
  for (NSString *name in [[d allKeys] sortedArrayUsingSelector:@selector(compare:)])
    {
      [support addObject:[[DCVoicePack alloc] initWithName:name
                                                     entry:[d objectForKey:name]]];
    }
  _languages = [langs copy];
  _sortedLanguages = [[langs allValues] sortedArrayUsingComparator:
    ^NSComparisonResult(DCLanguage *a, DCLanguage *b) {
      return [[a code] compare:[b code]];
    }];
  _packs = [packs copy];
  _support = [support copy];
  _baseURL = [[plist objectForKey:@"BaseURL"] copy];
  _revision = [[plist objectForKey:@"Revision"] copy];
  if ([_languages count] == 0 || _baseURL == nil || _revision == nil)
    {
      return nil;
    }
  return self;
}

- (NSArray *)languages
{
  return _sortedLanguages;
}

- (DCLanguage *)languageWithCode:(NSString *)code
{
  if (code == nil)
    {
      return nil;
    }
  return [_languages objectForKey:code];
}

- (DCVoicePack *)packNamed:(NSString *)name
{
  if (name == nil)
    {
      return nil;
    }
  return [_packs objectForKey:name];
}

- (NSArray *)packs
{
  return [[_packs allValues] sortedArrayUsingComparator:
    ^NSComparisonResult(DCVoicePack *a, DCVoicePack *b) {
      return [[a name] compare:[b name]];
    }];
}

- (NSArray *)supportFiles
{
  return _support;
}

- (NSArray *)languagesInPack:(NSString *)pack
{
  NSMutableArray *out = [NSMutableArray array];

  for (DCLanguage *l in _sortedLanguages)
    {
      if ([[l pack] isEqualToString:pack])
        {
          [out addObject:l];
        }
    }
  return out;
}

/* Which installed voices hold which language is not in the catalog's
   Languages table (it names one voice per language), so it is read from
   the pack names: "en-ru-uk" holds "en". */
static BOOL
PackHoldsLanguage(NSString *pack, DCLanguage *lang)
{
  NSArray *parts = [pack componentsSeparatedByString:@"-"];

  if ([[lang pack] isEqualToString:pack])
    {
      return YES;
    }
  return [parts containsObject:[lang code]];
}

- (NSString *)packForLanguage:(NSString *)code installed:(NSSet *)installed
{
  DCLanguage *lang = [self languageWithCode:code];

  if (lang == nil)
    {
      return nil;
    }
  if ([installed containsObject:[lang pack]])
    {
      return [lang pack];
    }
  for (NSString *pack in [[installed allObjects] sortedArrayUsingSelector:@selector(compare:)])
    {
      if ([_packs objectForKey:pack] != nil && PackHoldsLanguage(pack, lang))
        {
          return pack;
        }
    }
  return [lang pack];
}

- (NSString *)languageForLocales:(NSArray *)identifiers
{
  for (NSString *ident in identifiers)
    {
      NSString *norm = [ident stringByReplacingOccurrencesOfString:@"_"
                                                        withString:@"-"];
      NSArray *parts = [norm componentsSeparatedByString:@"-"];
      NSString *base = [[parts objectAtIndex:0] lowercaseString];
      NSString *script = nil;

      if ([parts count] > 1 && [[parts objectAtIndex:1] length] == 4)
        {
          script = [parts objectAtIndex:1];
        }
      /* Chinese is chosen by its script; a region alone says which
         script people there write. */
      if ([base isEqualToString:@"zh"])
        {
          BOOL traditional = [script isEqualToString:@"Hant"]
            || (script == nil && [parts count] > 1
                && ([[parts objectAtIndex:1] isEqualToString:@"TW"]
                    || [[parts objectAtIndex:1] isEqualToString:@"HK"]
                    || [[parts objectAtIndex:1] isEqualToString:@"MO"]));
          return traditional ? @"zh-Hant" : @"zh-Hans";
        }
      if (script != nil)
        {
          NSString *withScript = [NSString stringWithFormat:@"%@-%@", base, script];
          if ([self languageWithCode:withScript] != nil)
            {
              return withScript;
            }
        }
      if ([self languageWithCode:base] != nil)
        {
          return base;
        }
      /* The catalog names some languages by a variant only ("uz-Latn",
         "ku-Kurmanji"); the first of them stands for the language. */
      for (DCLanguage *l in _sortedLanguages)
        {
          if ([[l baseCode] isEqualToString:base])
            {
              return [l code];
            }
        }
    }
  return @"en";
}

- (NSURL *)URLForFile:(NSString *)file
{
  NSString *s = [NSString stringWithFormat:@"%@/%@/%@", _baseURL, _revision, file];

  return [NSURL URLWithString:s];
}

@end
