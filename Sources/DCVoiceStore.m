/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCVoiceStore.h"
#import "DCVoiceCatalog.h"
#import "DCThreads.h"
#import "DCFetch.h"

#include <stdatomic.h>
#include <unistd.h>
#import "DCPath.h"

typedef struct
{
  void (^progress)(unsigned long long, unsigned long long);
  unsigned long long offset;
  unsigned long long total;
  atomic_int *cancel;
  double lastReport;
} ProgressContext;

static int
ReportProgress(void *ctx, uint64_t done, uint64_t total)
{
  ProgressContext *p = ctx;
  NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];

  (void)total;
  if (atomic_load(p->cancel))
    {
      return 1;
    }
  /* Ten reports a second are enough for a progress bar. */
  if (p->progress != nil && now - p->lastReport >= 0.1)
    {
      p->lastReport = now;
      p->progress(p->offset + done, p->total);
    }
  return 0;
}

@implementation DCVoiceStore
{
  atomic_int _cancel;
  BOOL _installing;
  NSString *_bundled;
}

+ (NSString *)defaultDirectory
{
  NSString *dir = [[NSUserDefaults standardUserDefaults]
                    stringForKey:@"DCVoicesDirectory"];
  NSArray *paths;

  if ([dir length] > 0)
    {
      return [dir stringByExpandingTildeInPath];
    }
  paths = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                              NSUserDomainMask, YES);
  if ([paths count] == 0)
    {
      paths = [NSArray arrayWithObject:
        [NSHomeDirectory() stringByAppendingPathComponent:
          @"Library/Application Support"]];
    }
  return [[[paths objectAtIndex:0] stringByAppendingPathComponent:@"Dictate"]
           stringByAppendingPathComponent:@"Voices"];
}

- (instancetype)initWithCatalog:(DCVoiceCatalog *)catalog
                      directory:(NSString *)directory
{
  return [self initWithCatalog:catalog directory:directory bundledDirectory:nil];
}

- (instancetype)initWithCatalog:(DCVoiceCatalog *)catalog
                      directory:(NSString *)directory
               bundledDirectory:(NSString *)bundled
{
  self = [super init];
  if (self != nil)
    {
      _catalog = catalog;
      _directory = [directory copy];
      _bundled = [bundled copy];
      atomic_init(&_cancel, 0);
    }
  return self;
}

/* Where the file is, or where a download puts it. */
- (NSString *)pathOfFile:(DCVoicePack *)p
{
  NSString *path = [_directory stringByAppendingPathComponent:[p installedName]];
  NSString *shipped = [_bundled stringByAppendingPathComponent:[p installedName]];
  NSFileManager *fm = [NSFileManager defaultManager];

  if (shipped != nil && ![fm fileExistsAtPath:path]
      && [fm fileExistsAtPath:shipped])
    {
      return shipped;
    }
  return path;
}

- (NSString *)pathOfPack:(NSString *)pack
{
  DCVoicePack *p = [_catalog packNamed:pack];

  return p == nil ? nil : [self pathOfFile:p];
}

- (NSString *)pathOfSupportFile:(NSString *)name
{
  for (DCVoicePack *p in [_catalog supportFiles])
    {
      if ([[p name] isEqualToString:name])
        {
          return [self pathOfFile:p];
        }
    }
  return nil;
}

- (BOOL)isHere:(DCVoicePack *)p
{
  return [[NSFileManager defaultManager] fileExistsAtPath:[self pathOfFile:p]];
}

- (NSSet *)installedPacks
{
  NSMutableSet *out = [NSMutableSet set];

  for (DCVoicePack *p in [_catalog packs])
    {
      if ([self isHere:p])
        {
          [out addObject:[p name]];
        }
    }
  return out;
}

- (BOOL)hasSupportFiles
{
  for (DCVoicePack *p in [_catalog supportFiles])
    {
      if (![self isHere:p])
        {
          return NO;
        }
    }
  return YES;
}

/* The files the pack still needs, support files first. */
- (NSArray *)missingFilesForPack:(NSString *)pack
{
  NSMutableArray *out = [NSMutableArray array];
  DCVoicePack *p = [_catalog packNamed:pack];

  for (DCVoicePack *s in [_catalog supportFiles])
    {
      if (![self isHere:s])
        {
          [out addObject:s];
        }
    }
  if (p != nil && ![self isHere:p])
    {
      [out addObject:p];
    }
  return out;
}

- (unsigned long long)bytesToInstallPack:(NSString *)pack
{
  unsigned long long sum = 0;

  for (DCVoicePack *p in [self missingFilesForPack:pack])
    {
      sum += [p bytes];
    }
  return sum;
}

- (BOOL)fetchFile:(DCVoicePack *)file
           offset:(unsigned long long)offset
            total:(unsigned long long)total
         progress:(void (^)(unsigned long long done, unsigned long long total))progress
            error:(NSString **)error
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *final = [_directory stringByAppendingPathComponent:[file installedName]];
  NSString *gz = [final stringByAppendingString:@".download"];
  NSString *unpacked = [final stringByAppendingString:@".part"];
  NSString *url = [[_catalog URLForFile:[file file]] absoluteString];
  ProgressContext ctx = { progress, offset, total, &_cancel, 0 };
  char err[512] = "", hex[65];
  int rc;

  if (![fm fileExistsAtPath:_directory]
      && ![fm createDirectoryAtPath:_directory
        withIntermediateDirectories:YES
                         attributes:nil
                              error:NULL])
    {
      if (error != NULL)
        {
          *error = [NSString stringWithFormat:@"%@ could not be created", _directory];
        }
      return NO;
    }
  rc = dc_fetch_url([url UTF8String], DCPath(gz),
                    ReportProgress, &ctx, err, sizeof err);
  if (rc != DC_FETCH_OK)
    {
      if (error != NULL)
        {
          *error = rc == DC_FETCH_CANCELLED ? nil
            : [NSString stringWithUTF8String:err];
        }
      return NO;
    }
  if (dc_sha256_file(DCPath(gz), hex) != 0
      || ![[NSString stringWithUTF8String:hex] isEqualToString:[file sha256]])
    {
      unlink(DCPath(gz));
      if (error != NULL)
        {
          *error = @"the downloaded file is not the one expected";
        }
      return NO;
    }
  if (![[[file file] pathExtension] isEqualToString:@"gz"])
    {
      rc = dc_replace_file(DCPath(gz),
                  DCPath(final));
    }
  else
    {
      rc = dc_gunzip_file(DCPath(gz),
                          DCPath(unpacked), err, sizeof err);
      unlink(DCPath(gz));
      if (rc == 0)
        {
          rc = dc_replace_file(DCPath(unpacked),
                      DCPath(final));
        }
    }
  if (rc != 0)
    {
      if (error != NULL)
        {
          *error = err[0] ? [NSString stringWithUTF8String:err]
            : @"the file could not be put in place";
        }
      return NO;
    }
  return YES;
}

- (void)installPack:(NSString *)pack
           progress:(void (^)(unsigned long long done, unsigned long long total))progress
         completion:(void (^)(NSString *error))done
{
  NSArray *files = [self missingFilesForPack:pack];
  unsigned long long total = [self bytesToInstallPack:pack];
  void (^pg)(unsigned long long, unsigned long long) = [progress copy];
  void (^cb)(NSString *) = [done copy];
  void (^mainProgress)(unsigned long long, unsigned long long);

  mainProgress = pg == nil ? nil : ^(unsigned long long d, unsigned long long t) {
    DCOnMain(^{ pg(d, t); });
  };
  atomic_store(&_cancel, 0);
  _installing = YES;
  DCDetach(^{
    unsigned long long offset = 0;
    NSString *failure = nil;
    BOOL ok = YES;

    for (DCVoicePack *f in files)
      {
        @autoreleasepool
          {
            NSString *e = nil;

            ok = [self fetchFile:f offset:offset total:total
                        progress:mainProgress error:&e];
            if (!ok)
              {
                failure = e;
                break;
              }
            offset += [f bytes];
          }
      }
    DCOnMain(^{
      self->_installing = NO;
      if (!atomic_load(&self->_cancel))
        {
          cb(ok ? nil : (failure ? failure : @"the download failed"));
        }
    });
  });
}

- (void)cancel
{
  atomic_store(&_cancel, 1);
}

- (BOOL)isInstalling
{
  return _installing;
}

- (BOOL)removePack:(NSString *)pack error:(NSString **)error
{
  DCVoicePack *p = [_catalog packNamed:pack];
  /* Only a downloaded file: the application's own are not ours to delete. */
  NSString *path = [_directory stringByAppendingPathComponent:[p installedName]];
  NSError *e = nil;

  if (p == nil
      || ![[NSFileManager defaultManager] removeItemAtPath:path error:&e])
    {
      if (error != NULL)
        {
          *error = [e localizedDescription];
        }
      return NO;
    }
  return YES;
}

@end
