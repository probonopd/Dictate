/* t_Model.m - the languages and voices of the catalog, the text built from
 * TinyASR's events, the dictation states and the numbers the window shows.
 * Headless.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#import "DCVoiceCatalog.h"
#import "DCTranscript.h"
#import "DCDictationMachine.h"
#import "DCFormat.h"

static NSString * const kToolDescription = @"Catalog, transcript, states and formats";

static DCVoiceCatalog *
Catalog(void)
{
  return [DCVoiceCatalog catalogWithContentsOfFile:@"../../Resources/Voices.plist"];
}

static NSString *
Text(NSString *json)
{
  DCTranscript *t = [[DCTranscript new] autorelease];

  [t applyEventsJSON:json];
  return [t text];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  printf("# %s\n", [kToolDescription UTF8String]);

  START_SET("the catalog of voices")
    DCVoiceCatalog *c = Catalog();
    NSSet *none = [NSSet set];
    PASS(c != nil, "Voices.plist is read");
    PASS([[c languages] count] == 92, "it has 92 languages (%lu)",
         (unsigned long)[[c languages] count]);
    PASS([[c packs] count] == 37, "it has 37 voices");
    PASS([[c supportFiles] count] == 2, "and two files every voice needs");
    for (DCLanguage *l in [c languages])
      {
        if ([c packNamed:[l pack]] == nil || [[l englishName] length] == 0)
          {
            PASS(NO, "%s has a voice and a name", [[l code] UTF8String]);
          }
      }
    for (DCVoicePack *p in [c packs])
      {
        if ([[p sha256] length] != 64 || [p bytes] < 1000000
            || ![[p file] hasSuffix:@".tzf.gz"])
          {
            PASS(NO, "%s has a checksum, a size and a file", [[p name] UTF8String]);
          }
        if ([[c languagesInPack:[p name]] count] == 0)
          {
            PASS(NO, "%s serves a language", [[p name] UTF8String]);
          }
      }
    PASS_EQUAL([[c packNamed:@"en-ru-uk"] installedName], @"en-ru-uk.tzf",
               "a voice is unpacked to its .tzf");
    PASS_EQUAL([c packForLanguage:@"en" installed:none], @"en-ru-uk",
               "English comes with Russian and Ukrainian");
    PASS_EQUAL([c packForLanguage:@"bn" installed:none], @"bn",
               "Bengali has a voice of its own");
    PASS_EQUAL([c packForLanguage:@"en" installed:[NSSet setWithObject:@"en-es-it-pt"]],
               @"en-es-it-pt", "an installed voice that holds the language is used");
    PASS_EQUAL([c packForLanguage:@"en" installed:[NSSet setWithObject:@"uz"]],
               @"en-ru-uk", "but not one whose English is only a part of Uzbek");
    PASS_EQUAL([c packForLanguage:@"bn" installed:[NSSet setWithObject:@"gu-bn-pa-si-or-as"]],
               @"gu-bn-pa-si-or-as", "Bengali from the voice of six languages of India");
    PASS_EQUAL([c packForLanguage:@"de" installed:[NSSet set]], @"fr-de", "German comes with French");
    PASS([c packForLanguage:@"xx" installed:none] == nil, "an unknown language has no voice");
    PASS_EQUAL([[c languageWithCode:@"zh-Hant"] baseCode], @"zh", "a script is not part of the language");
    PASS_EQUAL([[c languageWithCode:@"sr_latn"] baseCode], @"sr", "nor with an underscore");
    PASS_EQUAL([[c languageWithCode:@"zh-Hant"] variant], @"Traditional", "the variant has a name");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"de_DE"]], @"de", "German from de_DE");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"pt-BR"]], @"pt", "Portuguese from pt-BR");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"zh_TW"]], @"zh-Hant", "Taiwan writes Traditional");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"zh-Hans-HK"]], @"zh-Hans", "an explicit script wins");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"zh_CN"]], @"zh-Hans", "China writes Simplified");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"uz_UZ"]], @"uz-Cyrl", "Uzbek by its first variant");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"uz-Latn"]], @"uz-Latn", "Uzbek by its script");
    PASS_EQUAL(([c languageForLocales:[NSArray arrayWithObjects:@"tlh", @"fr_CA", nil]]), @"fr",
               "the first known of several");
    PASS_EQUAL([c languageForLocales:[NSArray arrayWithObject:@"C"]], @"en", "English when nothing matches");
    PASS_EQUAL([[c URLForFile:@"models/fr-de.tzf.gz"] absoluteString],
               @"https://huggingface.co/TelegramMessenger/TinyASR/resolve/7a22af6ecb5b28aab96afb92be6b528b079a4d7d/models/fr-de.tzf.gz",
               "files come from a fixed revision");
    {
      DCVoiceCatalog *empty = [DCVoiceCatalog alloc];
      empty = [empty initWithPropertyList:[NSDictionary dictionary]];
      PASS(empty == nil, "an empty catalog is refused");
    }
  END_SET("the catalog of voices")

  START_SET("the transcript")
    DCTranscript *t = [[DCTranscript new] autorelease];
    PASS([t isEmpty], "starts empty");
    PASS([t applyEventsJSON:@"[{\"type\":\"partial\",\"open\":[{\"text\":\"Hello\",\"start\":0.1,\"end\":0.4}],\"tail\":[{\"text\":\"wor\",\"start\":0.5,\"end\":0.6}]}]"],
         "partial words are taken");
    PASS_EQUAL([t text], @"Hello wor", "and shown");
    PASS([t finalLength] == 0, "but none of it is final");
    [t applyEventsJSON:@"[{\"type\":\"partial\",\"open\":[{\"text\":\"Hello\",\"start\":0.1,\"end\":0.4}],\"tail\":[{\"text\":\"world\",\"start\":0.5,\"end\":0.8}]}]"];
    PASS_EQUAL([t text], @"Hello world", "a new partial replaces the last");
    [t applyEventsJSON:@"[{\"type\":\"commit\",\"words\":[{\"text\":\"Hello,\",\"start\":0.1,\"end\":0.4},{\"text\":\"world.\",\"start\":0.5,\"end\":0.8}]},{\"type\":\"eou\",\"at\":1.0,\"p\":0.9}]"];
    PASS_EQUAL([t text], @"Hello, world.", "a commit makes the words final");
    PASS([t finalLength] == 13, "all of it");
    [t applyEventsJSON:@"[{\"type\":\"partial\",\"open\":[],\"tail\":[{\"text\":\"How\",\"start\":1.2,\"end\":1.4}]}]"];
    PASS_EQUAL([t text], @"Hello, world. How", "the next sentence follows with a space");
    PASS([t finalLength] == 13, "and is not final yet");
    [t dropPartial];
    PASS_EQUAL([t text], @"Hello, world.", "dropping the partial leaves the final words");
    [t applyEventsJSON:@"[{\"type\":\"commit\",\"words\":[{\"text\":\"\\n\\n\",\"start\":2,\"end\":2,\"join\":true},{\"text\":\"Next\",\"start\":2,\"end\":2.2}]}]"];
    PASS_EQUAL([t text], @"Hello, world.\n\nNext", "a paragraph break joins and the next word follows it without a space");
    [t applyEventsJSON:@"[{\"type\":\"replace\",\"words\":[{\"text\":\"Hello,\",\"start\":0.1,\"end\":0.4},{\"text\":\"world.\",\"start\":0.5,\"end\":0.8}]}]"];
    PASS_EQUAL([t text], @"Hello, world.", "replace sets every final word anew");
    PASS(![t applyEventsJSON:@"{\"type\":\"commit\"}"], "an object is not an event list");
    PASS(![t applyEventsJSON:@"[{"], "nor is broken JSON");
    PASS_EQUAL([t text], @"Hello, world.", "and change nothing");
    [t applyEventsJSON:@"[{\"type\":\"commit\",\"words\":[{\"start\":1},{\"text\":7},\"x\"]},{\"type\":\"what\"},3]"];
    PASS_EQUAL([t text], @"Hello, world.", "words and events of the wrong shape are passed over");
    [t reset];
    PASS([t isEmpty], "reset empties it");
    PASS_EQUAL(Text(@"[{\"type\":\"commit\",\"words\":[{\"text\":\"\\u4f60\",\"start\":0,\"end\":0.2,\"join\":true},{\"text\":\"\\u597d\",\"start\":0.2,\"end\":0.4,\"join\":true}]}]"),
               @"\u4f60\u597d", "Chinese characters join");
    [t applyEventsJSON:@"[{\"type\":\"commit\",\"words\":[{\"text\":\"\\u4f60\",\"start\":0,\"end\":0.2,\"join\":true}]}]"];
    PASS([t startsJoined], "and say so");
    PASS(DCNeedsSpaceAfter('d', NO), "a space after a word");
    PASS(!DCNeedsSpaceAfter(' ', NO), "none after a space");
    PASS(!DCNeedsSpaceAfter('\n', NO), "none after a line break");
    PASS(!DCNeedsSpaceAfter(0, NO), "none at the start");
    PASS(!DCNeedsSpaceAfter('d', YES), "none before joined text");
    PASS_EQUAL(DCAppendPieces(@"", @"[{\"text\":\"One.\",\"start\":0,\"end\":1},{\"text\":\"Two.\",\"start\":1,\"end\":2}]", NO),
               @"One. Two.", "file pieces are separated by spaces");
    PASS_EQUAL(DCAppendPieces(@"One.", @"[{\"text\":\"Two.\",\"start\":1,\"end\":2}]", NO),
               @"One. Two.", "also from one batch to the next");
    PASS_EQUAL(DCAppendPieces(@"\u4e00\u3002", @"[{\"text\":\"\u4e8c\u3002\",\"start\":1,\"end\":2}]", YES),
               @"\u4e00\u3002\u4e8c\u3002", "not in Chinese");
    PASS_EQUAL(DCAppendPieces(@"x", @"nonsense", NO), @"x", "broken pieces add nothing");
    PASS(DCLanguageIsUnspaced(@"zh-Hant") && DCLanguageIsUnspaced(@"ja-Kana")
         && DCLanguageIsUnspaced(@"yue") && !DCLanguageIsUnspaced(@"th")
         && !DCLanguageIsUnspaced(@"en"), "which languages write without spaces");
  END_SET("the transcript")

  START_SET("the dictation states")
    DCDictationMachine *m = [[DCDictationMachine new] autorelease];
    int s, e, reached[DCStateCount] = { 0 };
    PASS([m state] == DCStateNeedsVoice, "starts without a voice");
    PASS(![m handleEvent:DCEventUserToggle], "nothing can be dictated without a voice");
    PASS([m handleEvent:DCEventUserDownload] && [m state] == DCStateDownloading, "downloading");
    PASS(![m handleEvent:DCEventVoiceFound], "the language does not change while downloading");
    PASS([m handleEvent:DCEventUserCancel] && [m state] == DCStateNeedsVoice, "a download can be cancelled");
    [m handleEvent:DCEventUserDownload];
    PASS([m handleEvent:DCEventDownloadDone] && [m state] == DCStateLoading, "a downloaded voice is loaded");
    PASS([m handleEvent:DCEventLoadDone] && [m state] == DCStateReady, "and then ready");
    PASS([m handleEvent:DCEventUserToggle] && [m state] == DCStateListening, "the button starts listening");
    PASS(![m handleEvent:DCEventUserTranscribeFile], "no file while listening");
    PASS(![m handleEvent:DCEventVoiceMissing], "no other language while listening");
    PASS([m handleEvent:DCEventUserToggle] && [m state] == DCStateFinishing, "the button again finishes");
    PASS(![m handleEvent:DCEventUserToggle], "pressing it while finishing does nothing");
    PASS([m handleEvent:DCEventFinishDone] && [m state] == DCStateReady, "and the text is complete");
    [m handleEvent:DCEventUserToggle];
    PASS([m handleEvent:DCEventCaptureFailed] && [m state] == DCStateReady, "a lost microphone ends listening");
    [m handleEvent:DCEventUserToggle];
    PASS([m handleEvent:DCEventUserCancel] && [m state] == DCStateReady, "Escape stops listening");
    PASS([m handleEvent:DCEventUserTranscribeFile] && [m state] == DCStateTranscribing, "a file");
    PASS([m handleEvent:DCEventFileDone] && [m state] == DCStateReady, "is done");
    PASS([m handleEvent:DCEventVoiceMissing] && [m state] == DCStateNeedsVoice, "another language without a voice");
    PASS([m handleEvent:DCEventVoiceFound] && [m state] == DCStateLoading, "one with a voice");
    PASS([m handleEvent:DCEventLoadFailed] && [m state] == DCStateNeedsVoice, "a voice that cannot be read is offered again");
    /* Every state is reached from the start. */
    reached[DCStateNeedsVoice] = 1;
    for (int round = 0; round < DCStateCount; round++)
      {
        for (s = 0; s < DCStateCount; s++)
          {
            if (!reached[s])
              {
                continue;
              }
            for (e = 0; e < DCEventCount; e++)
              {
                int t = [DCDictationMachine targetOfEvent:e inState:s];
                if (t >= 0)
                  {
                    reached[t] = 1;
                  }
              }
          }
      }
    for (s = 0; s < DCStateCount; s++)
      {
        PASS(reached[s], "%s can be reached", [[DCDictationMachine nameOfState:s] UTF8String]);
      }
    /* Every state can get back to Ready, so nothing gets stuck. */
    for (s = 0; s < DCStateCount; s++)
      {
        BOOL back = (s == DCStateReady);
        for (e = 0; e < DCEventCount && !back; e++)
          {
            int t = [DCDictationMachine targetOfEvent:e inState:s];
            if (t == DCStateReady
                || (t >= 0 && [DCDictationMachine targetOfEvent:DCEventLoadDone inState:t] == DCStateReady))
              {
                back = YES;
              }
          }
        PASS(back || s == DCStateNeedsVoice || s == DCStateDownloading,
             "%s leads back to Ready", [[DCDictationMachine nameOfState:s] UTF8String]);
      }
    for (s = 0; s < DCStateCount; s++)
      {
        BOOL toggle = [DCDictationMachine targetOfEvent:DCEventUserToggle inState:s] >= 0;
        PASS(toggle == [DCDictationMachine canToggleInState:s],
             "the button is enabled exactly where it works (%s)",
             [[DCDictationMachine nameOfState:s] UTF8String]);
        PASS(([DCDictationMachine targetOfEvent:DCEventVoiceFound inState:s] >= 0)
             == [DCDictationMachine canChooseLanguageInState:s],
             "the language menu is enabled exactly where it works (%s)",
             [[DCDictationMachine nameOfState:s] UTF8String]);
        PASS(([DCDictationMachine targetOfEvent:DCEventUserCancel inState:s] >= 0)
             == [DCDictationMachine canCancelInState:s],
             "Cancel is offered exactly where it works (%s)",
             [[DCDictationMachine nameOfState:s] UTF8String]);
      }
    for (s = 0; s < DCStateCount; s++)
      {
        PASS([DCDictationMachine canPressButtonInState:s]
             == ([DCDictationMachine targetOfEvent:[DCDictationMachine buttonEventInState:s] inState:s] >= 0),
             "the microphone button does something exactly where it is enabled (%s)",
             [[DCDictationMachine nameOfState:s] UTF8String]);
      }
    PASS([DCDictationMachine buttonEventInState:DCStateTranscribing] == DCEventUserCancel,
         "while a file is transcribed the button stops it");
    PASS(![DCDictationMachine canEditTextInState:DCStateListening]
         && [DCDictationMachine canEditTextInState:DCStateReady],
         "the text can be edited only when no words are coming in");
    PASS([DCDictationMachine targetOfEvent:DCEventCount inState:DCStateReady] == -1
         && [DCDictationMachine targetOfEvent:DCEventUserToggle inState:DCStateCount] == -1,
         "out of range is refused");
  END_SET("the dictation states")

  START_SET("formats")
    PASS_EQUAL(DCFormatMegabytes(33400935, @"."), @"33 MB", "a voice");
    PASS_EQUAL(DCFormatMegabytes(2651687, @","), @"2,7 MB", "one decimal below ten, with the separator");
    PASS_EQUAL(DCFormatMegabytes(20000, @"."), @"0.1 MB", "a little is never nothing");
    PASS_EQUAL(DCFormatMegabytes(0, @"."), @"0.0 MB", "nothing");
    PASS_EQUAL(DCFormatProgress(12345678, 33400935, @"%@ of %@ MB", @"."), @"12 of 33 MB", "progress");
    PASS_EQUAL(DCFormatProgress(1500000, 2651687, @"%@ of %@ MB", @"."), @"1.5 of 2.7 MB", "small progress");
    PASS_EQUAL(DCFormatProgress(50, 10, @"%@ of %@ MB", @"."), @"0.0 of 0.0 MB", "never more done than all");
    PASS_EQUAL(DCFormatDuration(7.9), @"0:07", "seconds");
    PASS_EQUAL(DCFormatDuration(750), @"12:30", "minutes");
    PASS_EQUAL(DCFormatDuration(3723), @"1:02:03", "hours");
    PASS_EQUAL(DCFormatDuration(-3), @"0:00", "never negative");
  END_SET("formats")

  [arp release];
  return 0;
}
