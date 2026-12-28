/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * The languages Dictate understands and the voices (TinyASR model packs)
 * that hold them, read from Voices.plist.  One voice often serves several
 * languages: the English, Russian and Ukrainian voice is one download.
 * Foundation only.
 */

#import <Foundation/Foundation.h>

@interface DCLanguage : NSObject
/* The code TinyASR takes ("en", "zh-Hans", "ku-Kurmanji"). */
@property (nonatomic, readonly, copy) NSString *code;
/* The English names from the catalog, for when the system has none. */
@property (nonatomic, readonly, copy) NSString *englishName;
@property (nonatomic, readonly, copy) NSString *variant;
/* The voice this language is downloaded with. */
@property (nonatomic, readonly, copy) NSString *pack;
/* The code of the language without script or region ("zh"), as NSLocale
   names it. */
- (NSString *)baseCode;
@end

@interface DCVoicePack : NSObject
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly, copy) NSString *file;
@property (nonatomic, readonly) unsigned long long bytes;
@property (nonatomic, readonly, copy) NSString *sha256;
/* The file name once unpacked ("en-ru-uk.tzf", "silero_vad.onnx"). */
- (NSString *)installedName;
@end

@interface DCVoiceCatalog : NSObject

+ (instancetype)catalogWithContentsOfFile:(NSString *)path;
- (instancetype)initWithPropertyList:(NSDictionary *)plist;

/* Every language, by code. */
- (NSArray *)languages;
- (DCLanguage *)languageWithCode:(NSString *)code;
- (DCVoicePack *)packNamed:(NSString *)name;
- (NSArray *)packs;
/* The files every voice needs besides its own (speech detection,
   paragraphs). */
- (NSArray *)supportFiles;
/* The languages a voice holds, in code order. */
- (NSArray *)languagesInPack:(NSString *)pack;

/* The voice to use for a language: an installed one that holds it, so
   nothing is downloaded twice, else the one the catalog names. */
- (NSString *)packForLanguage:(NSString *)code installed:(NSSet *)installed;

/* The language to start with: the first of the given locale identifiers
   ("de_DE", "pt-BR", "zh-Hant-TW") that the catalog knows, by exact code,
   then by its language alone; English when none matches. */
- (NSString *)languageForLocales:(NSArray *)identifiers;

/* Where a file of the catalog is downloaded from. */
- (NSURL *)URLForFile:(NSString *)file;

@end
