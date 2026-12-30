/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * The voices on this computer, in Application Support/Dictate/Voices,
 * and getting a voice that is missing: each file is downloaded, checked
 * against the SHA-256 of the catalog, unpacked and only then put in
 * place, so a voice is either whole or not there.  Voices that come with
 * the application are read where they are.  Foundation only.
 */

#import <Foundation/Foundation.h>

@class DCVoiceCatalog, DCVoicePack;

@interface DCVoiceStore : NSObject

- (instancetype)initWithCatalog:(DCVoiceCatalog *)catalog
                      directory:(NSString *)directory;

/* `bundled` is a folder of voices that are only read; a file of the same
   name in `directory` goes first.  It need not exist. */
- (instancetype)initWithCatalog:(DCVoiceCatalog *)catalog
                      directory:(NSString *)directory
               bundledDirectory:(NSString *)bundled;

/* ~/Library/Application Support/Dictate/Voices, or where the default
   DCVoicesDirectory says. */
+ (NSString *)defaultDirectory;

@property (nonatomic, readonly) DCVoiceCatalog *catalog;
@property (nonatomic, readonly, copy) NSString *directory;

/* The names of the voices whose file is here. */
- (NSSet *)installedPacks;
- (BOOL)hasSupportFiles;
- (NSString *)pathOfPack:(NSString *)pack;
- (NSString *)pathOfSupportFile:(NSString *)name;

/* What downloading the pack would fetch, support files included, in
   bytes; 0 when everything is here. */
- (unsigned long long)bytesToInstallPack:(NSString *)pack;

/* Downloads what the pack needs on a background thread.  `progress` and
   `done` are called on the main thread; `done` gets nil when the voice is
   in place, and is not called after -cancel. */
- (void)installPack:(NSString *)pack
           progress:(void (^)(unsigned long long done, unsigned long long total))progress
         completion:(void (^)(NSString *error))done;
- (void)cancel;
- (BOOL)isInstalling;

/* Removes a voice from the computer. */
- (BOOL)removePack:(NSString *)pack error:(NSString **)error;

/* Fetches one file of the catalog into the store, synchronously (on the
   calling thread).  For the installer and the tests. */
- (BOOL)fetchFile:(DCVoicePack *)file
           offset:(unsigned long long)offset
            total:(unsigned long long)total
         progress:(void (^)(unsigned long long done, unsigned long long total))progress
            error:(NSString **)error;

@end
