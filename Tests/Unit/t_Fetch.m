/* t_Fetch.m - getting a voice: the SHA-256, unpacking, and a whole
 * installation from file:// URLs, checked and refused.  Headless, no
 * network.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "DCPath.h"
#import "DCFetch.h"
#import "DCVoiceCatalog.h"
#import "DCVoiceStore.h"

#include <zlib.h>

static NSString * const kToolDescription = @"Downloading, checking and unpacking voices";

static NSString *
Hex(const uint8_t *sum)
{
  NSMutableString *s = [NSMutableString string];
  int i;

  for (i = 0; i < 32; i++)
    {
      [s appendFormat:@"%02x", sum[i]];
    }
  return s;
}

static NSString *
Sha(NSString *text)
{
  uint8_t sum[32];
  NSData *d = [text dataUsingEncoding:NSUTF8StringEncoding];

  dc_sha256([d bytes], [d length], sum);
  return Hex(sum);
}

/* "file:///..." also for a path that starts with a drive letter. */
static NSString *
FileURL(NSString *path)
{
  path = [path stringByReplacingOccurrencesOfString:@"\\" withString:@"/"];
  return [NSString stringWithFormat:@"file://%@%@",
                   [path hasPrefix:@"/"] ? @"" : @"/", path];
}

static void
WriteGzip(NSString *path, NSData *data)
{
  gzFile f = gzopen(DCPath(path), "wb");

  gzwrite(f, [data bytes], (unsigned)[data length]);
  gzclose(f);
}

static NSString *
FileSha(NSString *path)
{
  char hex[65];

  if (dc_sha256_file(DCPath(path), hex) != 0)
    {
      return nil;
    }
  return [NSString stringWithUTF8String:hex];
}

/* Waits on the run loop until `flag` is set, at most ten seconds. */
static BOOL
WaitFor(volatile BOOL *flag)
{
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow:10];

  while (!*flag && [end timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                               beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    }
  return *flag;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat:@"t_Fetch-%d", [[NSProcessInfo processInfo] processIdentifier]]];
  NSString *server = [root stringByAppendingPathComponent:@"server/rev1/models"];
  NSString *voices = [root stringByAppendingPathComponent:@"Voices"];
  NSMutableData *big = [NSMutableData data];
  char err[256];
  int i;

  printf("# %s\n", [kToolDescription UTF8String]);
  [fm createDirectoryAtPath:server withIntermediateDirectories:YES attributes:nil error:NULL];

  START_SET("SHA-256")
    PASS_EQUAL(Sha(@""), @"e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", "of nothing");
    PASS_EQUAL(Sha(@"abc"), @"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "of abc");
    PASS_EQUAL(Sha(@"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
               @"248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1", "across two blocks");
    PASS_EQUAL(Sha([@"" stringByPaddingToLength:1000000 withString:@"a" startingAtIndex:0]),
               @"cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0", "of a million a");
    PASS(dc_sha256_file("/nonexistent/file", (char[65]){0}) == -1, "a missing file has none");
  END_SET("SHA-256")

  for (i = 0; i < 300000; i++)
    {
      uint32_t v = (uint32_t)i * 2654435761u;
      [big appendBytes:&v length:sizeof v];
    }

  START_SET("unpacking")
    NSString *gz = [root stringByAppendingPathComponent:@"a.gz"];
    NSString *out = [root stringByAppendingPathComponent:@"a"];
    WriteGzip(gz, big);
    PASS(dc_gunzip_file(DCPath(gz), DCPath(out), err, sizeof err) == 0,
         "a gzip file is unpacked");
    PASS([[NSData dataWithContentsOfFile:out] isEqualToData:big], "to what was packed");
    [[NSData dataWithBytes:"not gzip at all" length:15] writeToFile:gz atomically:NO];
    PASS(dc_gunzip_file(DCPath(gz), DCPath(out), err, sizeof err) == 0,
         "a plain file passes through as zlib reads it");
    {
      NSData *packed;
      WriteGzip(gz, big);
      packed = [NSData dataWithContentsOfFile:gz];
      [[packed subdataWithRange:NSMakeRange(0, [packed length] / 2)] writeToFile:gz atomically:NO];
    }
    PASS(dc_gunzip_file(DCPath(gz), DCPath(out), err, sizeof err) == -1,
         "a cut gzip file is refused (%s)", err);
    PASS(![fm fileExistsAtPath:out], "and leaves nothing behind");
  END_SET("unpacking")

  START_SET("installing a voice")
    NSString *voiceGz = [server stringByAppendingPathComponent:@"xx-yy.tzf.gz"];
    NSString *vadGz = [server stringByAppendingPathComponent:@"vad.onnx.gz"];
    NSData *vad = [@"detector" dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *plist;
    DCVoiceCatalog *cat;
    DCVoiceStore *store;
    __block NSString *failure = @"not called";
    __block BOOL finished = NO;
    __block unsigned long long lastDone = 0, lastTotal = 0;
    unsigned long long bytes;

    WriteGzip(voiceGz, big);
    WriteGzip(vadGz, vad);
    plist = [NSDictionary dictionaryWithObjectsAndKeys:
      @"rev1", @"Revision",
      FileURL([root stringByAppendingPathComponent:@"server"]), @"BaseURL",
      [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObjectsAndKeys:@"models/xx-yy.tzf.gz", @"File",
          [NSNumber numberWithUnsignedLongLong:[[fm attributesOfItemAtPath:voiceGz error:NULL] fileSize]], @"Bytes",
          FileSha(voiceGz), @"SHA256", nil]
        forKey:@"xx-yy"], @"Packs",
      [NSDictionary dictionaryWithObject:
        [NSDictionary dictionaryWithObjectsAndKeys:@"models/vad.onnx.gz", @"File",
          [NSNumber numberWithUnsignedLongLong:[[fm attributesOfItemAtPath:vadGz error:NULL] fileSize]], @"Bytes",
          FileSha(vadGz), @"SHA256", nil]
        forKey:@"vad.onnx"], @"Support",
      [NSDictionary dictionaryWithObjectsAndKeys:
        [NSDictionary dictionaryWithObjectsAndKeys:@"Xish", @"Name", @"xx-yy", @"Pack", nil], @"xx",
        [NSDictionary dictionaryWithObjectsAndKeys:@"Yish", @"Name", @"xx-yy", @"Pack", nil], @"yy",
        nil], @"Languages",
      nil];
    cat = [[[DCVoiceCatalog alloc] initWithPropertyList:plist] autorelease];
    store = [[[DCVoiceStore alloc] initWithCatalog:cat directory:voices] autorelease];
    PASS([[store installedPacks] count] == 0 && ![store hasSupportFiles], "nothing is installed at first");
    bytes = [store bytesToInstallPack:@"xx-yy"];
    PASS(bytes == [[fm attributesOfItemAtPath:voiceGz error:NULL] fileSize]
                  + [[fm attributesOfItemAtPath:vadGz error:NULL] fileSize],
         "the voice and the detector are to be downloaded");
    [store installPack:@"xx-yy"
              progress:^(unsigned long long d, unsigned long long t) { lastDone = d; lastTotal = t; }
            completion:^(NSString *e) { failure = [e copy]; finished = YES; }];
    PASS(WaitFor(&finished), "the installation ends");
    PASS(failure == nil, "without an error (%s)", [failure UTF8String]);
    PASS([[store installedPacks] isEqual:[NSSet setWithObject:@"xx-yy"]] && [store hasSupportFiles],
         "the voice and the detector are here");
    PASS([[NSData dataWithContentsOfFile:[store pathOfPack:@"xx-yy"]] isEqualToData:big],
         "the voice is unpacked");
    PASS_EQUAL([NSString stringWithContentsOfFile:[store pathOfSupportFile:@"vad.onnx"]
                                         encoding:NSUTF8StringEncoding error:NULL],
               @"detector", "so is the detector");
    PASS(lastTotal == bytes && lastDone <= lastTotal, "progress counts toward the whole download");

    {
      NSString *empty = [root stringByAppendingPathComponent:@"empty"];
      DCVoiceStore *shipped = [[[DCVoiceStore alloc] initWithCatalog:cat
        directory:empty bundledDirectory:voices] autorelease];

      PASS([[shipped installedPacks] isEqual:[NSSet setWithObject:@"xx-yy"]]
           && [shipped hasSupportFiles] && [shipped bytesToInstallPack:@"xx-yy"] == 0,
           "voices that come with the application need no download");
      PASS_EQUAL([shipped pathOfPack:@"xx-yy"], [store pathOfPack:@"xx-yy"],
                 "and are read from there");
      PASS(![shipped removePack:@"xx-yy" error:NULL]
           && [fm fileExistsAtPath:[store pathOfPack:@"xx-yy"]],
           "they are not removed");
    }
    PASS([store bytesToInstallPack:@"xx-yy"] == 0, "nothing is left to download");
    PASS(([[[fm contentsOfDirectoryAtPath:voices error:NULL] sortedArrayUsingSelector:@selector(compare:)]
           isEqual:[NSArray arrayWithObjects:@"vad.onnx", @"xx-yy.tzf", nil]]),
         "and no temporary file is left");
    PASS([store removePack:@"xx-yy" error:NULL] && [[store installedPacks] count] == 0, "a voice can be removed");

    /* The server now sends something else. */
    WriteGzip(voiceGz, vad);
    finished = NO;
    [store installPack:@"xx-yy" progress:nil
            completion:^(NSString *e) { failure = [e copy]; finished = YES; }];
    WaitFor(&finished);
    PASS(failure != nil, "a file that is not the expected one is refused (%s)", [failure UTF8String]);
    PASS([[store installedPacks] count] == 0, "and not installed");
    PASS([[fm contentsOfDirectoryAtPath:voices error:NULL] isEqual:[NSArray arrayWithObject:@"vad.onnx"]],
         "and nothing of it is left");

    [fm removeItemAtPath:voiceGz error:NULL];
    finished = NO;
    [store installPack:@"xx-yy" progress:nil
            completion:^(NSString *e) { failure = [e copy]; finished = YES; }];
    WaitFor(&finished);
    PASS(failure != nil, "a file missing on the server is reported (%s)", [failure UTF8String]);
  END_SET("installing a voice")

  [fm removeItemAtPath:root error:NULL];
  [arp release];
  return 0;
}
