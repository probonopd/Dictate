/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCWindowController.h"
#import "DCDictationMachine.h"
#import "DCFFmpeg.h"
#import "DCPath.h"
#import "DCFormat.h"
#import "DCLayout.h"
#import "DCMicrophone.h"
#import "DCRecognizer.h"
#import "DCRecordButton.h"
#import "DCTranscript.h"
#import "DCVoiceCatalog.h"
#import "DCVoicePromptView.h"
#import "DCVoiceStore.h"

static NSString * const kLanguageKey = @"DCLanguage";
static NSString * const kCopyWhenDoneKey = @"DCCopyWhenDone";
static NSString * const kPlaySoundsKey = @"DCPlaySounds";
static NSString * const kMicrophoneInputKey = @"DCMicrophoneInput";

/* The sound that says the microphone opened or closed, as in Whisper. */
static NSString * const kCueFile = @"Sounds/Submarine.wav";

/* How long a note such as "Copied" stays in the status line. */
static const NSTimeInterval kNoteSeconds = 3.0;
/* The text is kept this long after the last change before it is saved. */
static const NSTimeInterval kSaveDelay = 1.0;

/* The file types offered when transcribing: what people record with. */
static NSArray *
AudioTypes(void)
{
  return [NSArray arrayWithObjects:@"wav", @"mp3", @"m4a", @"aac", @"ogg",
           @"oga", @"opus", @"flac", @"aif", @"aiff", @"wma", @"webm", @"mp4",
           @"m4v", @"mkv", @"mov", @"avi", @"amr", @"3gp", nil];
}

static BOOL
IsAudioFile(NSString *path)
{
  return [AudioTypes() containsObject:[[path pathExtension] lowercaseString]];
}

/* ---- the window, which lets Escape cancel ---------------------------- */

@interface DCWindow : NSWindow
@property (nonatomic, weak) DCWindowController *dictation;
@end

@interface DCWindowController ()
- (BOOL)cancelIfPossible;
- (BOOL)takeDroppedFiles:(NSArray *)paths;
@end

@implementation DCWindow

- (void)sendEvent:(NSEvent *)event
{
  if ([event type] == NSKeyDown
      && [[event charactersIgnoringModifiers] isEqualToString:@"\e"]
      && [_dictation cancelIfPossible])
    {
      return;
    }
  [super sendEvent:event];
}

@end

/* ---- the text, which takes audio files dropped on it ----------------- */

@interface DCTextView : NSTextView
@property (nonatomic, weak) DCWindowController *dictation;
@end

@implementation DCTextView

- (NSArray *)audioFilesIn:(id<NSDraggingInfo>)sender
{
  NSArray *files = [[sender draggingPasteboard] propertyListForType:NSFilenamesPboardType];
  NSMutableArray *audio = [NSMutableArray array];

  for (NSString *f in files)
    {
      if (IsAudioFile(f))
        {
          [audio addObject:f];
        }
    }
  return audio;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender
{
  if ([[self audioFilesIn:sender] count] > 0)
    {
      return NSDragOperationCopy;
    }
  return [super draggingEntered:sender];
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender
{
  if ([[self audioFilesIn:sender] count] > 0)
    {
      return NSDragOperationCopy;
    }
  return [super draggingUpdated:sender];
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender
{
  NSArray *audio = [self audioFilesIn:sender];

  if ([audio count] > 0)
    {
      return [_dictation takeDroppedFiles:audio];
    }
  return [super performDragOperation:sender];
}

@end

/* ---- names ------------------------------------------------------------ */

/* Names are given in the language the menus are in. */
static NSLocale *
InterfaceLocale(void)
{
  static NSLocale *locale;

  if (locale == nil)
    {
      NSString *ui = [[[NSBundle mainBundle] preferredLocalizations] firstObject];
      NSDictionary *codes = [NSDictionary dictionaryWithObjectsAndKeys:
        @"en", @"English", @"de", @"German", nil];
      NSString *code = [codes objectForKey:ui];

      locale = code ? [[NSLocale alloc] initWithLocaleIdentifier:code]
                    : [NSLocale currentLocale];
    }
  return locale;
}

static NSString *
LanguageName(DCLanguage *l)
{
  NSString *name = [InterfaceLocale() displayNameForKey:NSLocaleLanguageCode
                                                  value:[l baseCode]];

  if ([name length] == 0 || [name isEqualToString:[l baseCode]])
    {
      name = [l englishName];
    }
  else
    {
      /* Some languages write their names in lower case; in a menu each
         starts with a capital. */
      name = [[[name substringToIndex:1] uppercaseString]
               stringByAppendingString:[name substringFromIndex:1]];
    }
  if ([l variant] != nil)
    {
      name = [NSString stringWithFormat:@"%@ (%@)", name,
               [[NSBundle mainBundle] localizedStringForKey:[l variant]
                                                      value:[l variant]
                                                      table:nil]];
    }
  return name;
}

static NSString *
DecimalSeparator(void)
{
  NSString *sep = [[NSLocale currentLocale] objectForKey:NSLocaleDecimalSeparator];

  return [sep length] > 0 ? sep : @".";
}

/* "English, Russian and Ukrainian" */
static NSString *
ListOfNames(NSArray *names)
{
  NSUInteger n = [names count];

  if (n == 0)
    {
      return @"";
    }
  if (n == 1)
    {
      return [names objectAtIndex:0];
    }
  return [NSString stringWithFormat:NSLocalizedString(@"%@ and %@", @"the last two of a list"),
           [[names subarrayWithRange:NSMakeRange(0, n - 1)] componentsJoinedByString:@", "],
           [names lastObject]];
}

static NSUInteger
WordCount(NSString *text)
{
  NSUInteger n = 0;

  for (NSString *w in [text componentsSeparatedByCharactersInSet:
                         [NSCharacterSet whitespaceAndNewlineCharacterSet]])
    {
      if ([w length] > 0)
        {
          n++;
        }
    }
  return n;
}

static NSTextField *
Label(NSFont *font)
{
  NSTextField *f = [[NSTextField alloc] initWithFrame:NSZeroRect];

  [f setEditable:NO];
  [f setSelectable:NO];
  [f setBezeled:NO];
  [f setBordered:NO];
  [f setDrawsBackground:NO];
  [f setFont:font];
  [[f cell] setLineBreakMode:NSLineBreakByTruncatingTail];
  return f;
}

static CGFloat
LineHeight(NSTextField *f)
{
  return ceil([[f font] defaultLineHeightForFont]);
}

/* ---- the controller --------------------------------------------------- */

@implementation DCWindowController
{
  DCVoiceCatalog *_catalog;
  DCVoiceStore *_store;
  DCRecognizer *_recognizer;
  DCDictationMachine *_machine;
  DCTranscript *_transcript;
  DCMicrophone *_microphone;

  DCRecordButton *_button;
  NSTextField *_status;
  NSTextField *_detail;
  NSProgressIndicator *_fileBar;
  NSPopUpButton *_languages;
  NSScrollView *_scroll;
  DCTextView *_text;
  DCVoicePromptView *_prompt;
  NSTextField *_count;
  NSButton *_copyAll;

  NSString *_language;
  NSString *_pack;          /* the voice for _language */
  NSString *_loadedPack;    /* the voice in memory */
  NSMutableArray *_alerts;  /* alerts waiting for the one shown */
  NSString *_note;          /* a passing note, such as "Copied" */
  NSDate *_noteDate;

  /* Each job counts up, so a report of one that was cancelled or
     replaced is recognized and dropped. */
  NSUInteger _loadGeneration;
  NSUInteger _sessionGeneration;
  NSUInteger _fileGeneration;

  /* Where the words of the dictation or file go in the text. */
  NSUInteger _anchor;
  NSUInteger _insertedLength;
  NSString *_prefix;
  NSString *_fileText;
  NSString *_fileName;
  double _fileFraction;

  NSDate *_listeningSince;
  NSTimer *_clock;
  NSTimer *_saveTimer;

  /* Files waiting for the voice, or for the file before them. */
  NSMutableArray *_queuedFiles;
  /* The next file follows one just transcribed. */
  BOOL _continuesBatch;
}

- (instancetype)initWithCatalog:(DCVoiceCatalog *)catalog
{
  DCWindow *window;
  NSRect frame = NSMakeRect(0, 0, DC_WINDOW_WIDTH, DC_WINDOW_HEIGHT);

  window = [[DCWindow alloc] initWithContentRect:frame
                                       styleMask:NSTitledWindowMask | NSClosableWindowMask
                                                 | NSMiniaturizableWindowMask | NSResizableWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];
  self = [super initWithWindow:window];
  if (self == nil)
    {
      return nil;
    }
  [window setDictation:self];
  [window setTitle:@"Dictate"];
  [window setMinSize:NSMakeSize(DC_WINDOW_MIN_WIDTH, DC_WINDOW_MIN_HEIGHT)];
  [window setReleasedWhenClosed:NO];
  _catalog = catalog;
  _store = [[DCVoiceStore alloc] initWithCatalog:catalog
                                       directory:[DCVoiceStore defaultDirectory]
                                bundledDirectory:[[[NSBundle mainBundle] resourcePath]
                                  stringByAppendingPathComponent:@"Voices"]];
  _recognizer = [DCRecognizer new];
  _machine = [DCDictationMachine new];
  _transcript = [DCTranscript new];
  [self buildViews];
  [self loadText];
  [window center];
  [window setFrameAutosaveName:@"Dictate"];
  [self chooseLanguage:[self startLanguage]];
  [window makeFirstResponder:_button];
  return self;
}

/* ---- building the window -------------------------------------------- */

- (void)buildViews
{
  NSView *content = [[self window] contentView];
  NSRect b = [content bounds];
  CGFloat W = NSWidth(b), H = NSHeight(b);
  CGFloat left = METRICS_CONTENT_SIDE_MARGIN;
  CGFloat top = H - METRICS_CONTENT_TOP_MARGIN;
  CGFloat textX = left + DC_RECORD_SIDE + METRICS_BUTTON_HORIZ_INTERSPACE;
  CGFloat langX = W - METRICS_CONTENT_SIDE_MARGIN - DC_LANGUAGE_WIDTH;
  CGFloat statusW = langX - METRICS_BUTTON_HORIZ_INTERSPACE - textX;
  CGFloat midY = top - DC_RECORD_SIDE / 2;
  CGFloat textTop, bottom;
  NSFont *small = [NSFont systemFontOfSize:[NSFont smallSystemFontSize]];
  CGFloat statusH, detailH;

  _button = [[DCRecordButton alloc] initWithFrame:
    NSMakeRect(left, top - DC_RECORD_SIDE, DC_RECORD_SIDE, DC_RECORD_SIDE)];
  [_button setTarget:self];
  [_button setAction:@selector(toggleDictation:)];
  [_button setAutoresizingMask:NSViewMaxXMargin | NSViewMinYMargin];
  [content addSubview:_button];

  _status = Label([NSFont boldSystemFontOfSize:[NSFont systemFontSize]]);
  _detail = Label(small);
  statusH = LineHeight(_status);
  detailH = LineHeight(_detail);
  [_status setFrame:NSMakeRect(textX, midY + DC_STATUS_LINE_GAP / 2, statusW, statusH)];
  [_detail setFrame:NSMakeRect(textX, midY - DC_STATUS_LINE_GAP / 2 - detailH, statusW, detailH)];
  [_status setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
  [_detail setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
  [content addSubview:_status];
  [content addSubview:_detail];

  _fileBar = [[NSProgressIndicator alloc] initWithFrame:
    NSMakeRect(textX, midY - DC_STATUS_LINE_GAP / 2 - DC_PROMPT_PROGRESS_HEIGHT - (detailH - DC_PROMPT_PROGRESS_HEIGHT) / 2,
               statusW, DC_PROMPT_PROGRESS_HEIGHT)];
  [_fileBar setIndeterminate:NO];
  [_fileBar setMinValue:0];
  [_fileBar setMaxValue:1];
  [_fileBar setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
  [_fileBar setHidden:YES];
  [content addSubview:_fileBar];

  _languages = [[NSPopUpButton alloc] initWithFrame:
    NSMakeRect(langX, floor(midY - DC_POPUP_HEIGHT / 2), DC_LANGUAGE_WIDTH, DC_POPUP_HEIGHT)
                                          pullsDown:NO];
  [_languages setTarget:self];
  [_languages setAction:@selector(languageChosen:)];
  [_languages setAutoresizingMask:NSViewMinXMargin | NSViewMinYMargin];
  [content addSubview:_languages];

  /* The bottom row: how much text there is, and Copy All. */
  _copyAll = [[NSButton alloc] initWithFrame:NSZeroRect];
  [_copyAll setBezelStyle:NSRoundedBezelStyle];
  [_copyAll setTitle:NSLocalizedString(@"Copy All", @"button")];
  [_copyAll setTarget:self];
  [_copyAll setAction:@selector(copyAll:)];
  {
    CGFloat w = MAX(METRICS_BUTTON_MIN_WIDTH,
                    ceil([[_copyAll cell] cellSize].width + 2 * METRICS_BUTTON_TITLE_MIN_MARGIN));
    [_copyAll setFrame:NSMakeRect(W - METRICS_CONTENT_SIDE_MARGIN - w,
                                  METRICS_CONTENT_BOTTOM_MARGIN, w, METRICS_BUTTON_HEIGHT)];
  }
  [_copyAll setAutoresizingMask:NSViewMinXMargin | NSViewMaxYMargin];
  [content addSubview:_copyAll];

  _count = Label(small);
  [_count setTextColor:[NSColor disabledControlTextColor]];
  [_count setFrame:NSMakeRect(left,
                              METRICS_CONTENT_BOTTOM_MARGIN + (METRICS_BUTTON_HEIGHT - detailH) / 2,
                              NSMinX([_copyAll frame]) - METRICS_BUTTON_HORIZ_INTERSPACE - left,
                              detailH)];
  [_count setAutoresizingMask:NSViewWidthSizable | NSViewMaxYMargin];
  [content addSubview:_count];

  /* The text fills the rest. */
  textTop = top - DC_RECORD_SIDE - METRICS_BUTTON_VERT_INTERSPACE;
  bottom = METRICS_CONTENT_BOTTOM_MARGIN + METRICS_BUTTON_HEIGHT + METRICS_BUTTON_VERT_INTERSPACE;
  _scroll = [[NSScrollView alloc] initWithFrame:
    NSMakeRect(left, bottom, W - 2 * left, textTop - bottom)];
  [_scroll setHasVerticalScroller:YES];
  [_scroll setHasHorizontalScroller:NO];
  [_scroll setBorderType:NSBezelBorder];
  [_scroll setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  {
    NSSize size = [_scroll contentSize];
    _text = [[DCTextView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
  }
  [_text setDictation:self];
  [_text setMinSize:NSMakeSize(0, [_scroll contentSize].height)];
  [_text setMaxSize:NSMakeSize(FLT_MAX, FLT_MAX)];
  [_text setVerticallyResizable:YES];
  [_text setHorizontallyResizable:NO];
  [_text setAutoresizingMask:NSViewWidthSizable];
  [[_text textContainer] setWidthTracksTextView:YES];
  [_text setTextContainerInset:NSMakeSize(DC_TEXT_INSET, DC_TEXT_INSET)];
  [_text setRichText:NO];
  [_text setImportsGraphics:NO];
  [_text setAllowsUndo:YES];
  [_text setFont:[self textFont]];
  [_text setDelegate:(id)self];
  [_text registerForDraggedTypes:[NSArray arrayWithObject:NSFilenamesPboardType]];
  [_scroll setDocumentView:_text];
  [content addSubview:_scroll];

  _prompt = [[DCVoicePromptView alloc] initWithFrame:[_scroll frame]];
  [_prompt setAutoresizingMask:NSViewWidthSizable | NSViewHeightSizable];
  [_prompt setTarget:self];
  [_prompt setDownloadAction:@selector(downloadVoice:)];
  [_prompt setCancelAction:@selector(cancelOperation:)];
  [_prompt setHidden:YES];
  [content addSubview:_prompt];
}

- (NSFont *)textFont
{
  NSFont *f = [NSFont userFontOfSize:DC_TEXT_FONT_SIZE];

  return f ? f : [NSFont systemFontOfSize:DC_TEXT_FONT_SIZE];
}

- (NSDictionary *)textAttributes:(BOOL)final
{
  return [NSDictionary dictionaryWithObjectsAndKeys:
    [self textFont], NSFontAttributeName,
    final ? [NSColor textColor] : [NSColor disabledControlTextColor],
    NSForegroundColorAttributeName, nil];
}

/* ---- the language ----------------------------------------------------- */

- (NSString *)startLanguage
{
  NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kLanguageKey];
  NSMutableArray *locales = [NSMutableArray array];
  NSString *current = [[NSLocale currentLocale] localeIdentifier];
  NSString *lang = [[[NSProcessInfo processInfo] environment] objectForKey:@"LANG"];

  if ([_catalog languageWithCode:saved] != nil)
    {
      return saved;
    }
  if ([current length] > 0)
    {
      [locales addObject:current];
    }
  if ([lang length] > 0)
    {
      [locales addObject:[[lang componentsSeparatedByString:@"."] objectAtIndex:0]];
    }
  return [_catalog languageForLocales:locales];
}

- (NSSet *)readyPacks
{
  return [_store hasSupportFiles] ? [_store installedPacks] : [NSSet set];
}

- (BOOL)languageIsReady:(DCLanguage *)l installed:(NSSet *)installed
{
  return [installed containsObject:[_catalog packForLanguage:[l code] installed:installed]];
}

/* The languages whose voice is here come first. */
- (void)rebuildLanguageMenu
{
  NSSet *installed = [self readyPacks];
  NSMutableArray *ready = [NSMutableArray array];
  NSMutableArray *other = [NSMutableArray array];
  NSComparator byName = ^NSComparisonResult(NSArray *a, NSArray *b) {
    return [[a objectAtIndex:0] compare:[b objectAtIndex:0]
                                options:NSCaseInsensitiveSearch
                                  range:NSMakeRange(0, [[a objectAtIndex:0] length])
                                 locale:InterfaceLocale()];
  };
  NSMenu *menu = [_languages menu];

  for (DCLanguage *l in [_catalog languages])
    {
      NSArray *entry = [NSArray arrayWithObjects:LanguageName(l), [l code], nil];
      [([self languageIsReady:l installed:installed] ? ready : other) addObject:entry];
    }
  [ready sortUsingComparator:byName];
  [other sortUsingComparator:byName];
  [_languages removeAllItems];
  for (NSArray *group in [NSArray arrayWithObjects:ready, other, nil])
    {
      if (group == other && [ready count] > 0 && [other count] > 0)
        {
          [menu addItem:[NSMenuItem separatorItem]];
        }
      for (NSArray *entry in group)
        {
          NSMenuItem *item;

          [_languages addItemWithTitle:[entry objectAtIndex:0]];
          item = (NSMenuItem *)[_languages lastItem];
          [item setRepresentedObject:[entry objectAtIndex:1]];
          if ([[entry objectAtIndex:1] isEqualToString:_language])
            {
              [_languages selectItem:item];
            }
        }
    }
}

- (void)languageChosen:(id)sender
{
  NSString *code = [[_languages selectedItem] representedObject];

  (void)sender;
  if (code != nil && ![code isEqualToString:_language])
    {
      [self chooseLanguage:code];
    }
}

- (void)chooseLanguage:(NSString *)code
{
  if (![DCDictationMachine canChooseLanguageInState:[_machine state]])
    {
      [self rebuildLanguageMenu];
      return;
    }
  _language = [code copy];
  [[NSUserDefaults standardUserDefaults] setObject:_language forKey:kLanguageKey];
  [self rebuildLanguageMenu];
  [self checkVoice];
}

- (NSString *)languageName
{
  return LanguageName([_catalog languageWithCode:_language]);
}

/* ---- the voice -------------------------------------------------------- */

- (void)fire:(DCEvent)event
{
  if (![_machine handleEvent:event])
    {
      NSDebugLog(@"Dictate: %@ ignored in %@", [DCDictationMachine nameOfEvent:event],
                 [DCDictationMachine nameOfState:[_machine state]]);
    }
  [self render];
  if ([_machine state] == DCStateReady && [_queuedFiles count] > 0)
    {
      [self performSelector:@selector(startQueuedFile) withObject:nil afterDelay:0];
    }
}

- (void)startQueuedFile
{
  NSString *path;

  if ([_machine state] != DCStateReady || [_queuedFiles count] == 0)
    {
      return;
    }
  path = [_queuedFiles objectAtIndex:0];
  [_queuedFiles removeObjectAtIndex:0];
  [self transcribeFileAtPath:path];
}

- (void)checkVoice
{
  NSSet *installed = [self readyPacks];

  _pack = [_catalog packForLanguage:_language installed:installed];
  if (![installed containsObject:_pack])
    {
      [self fire:DCEventVoiceMissing];
      return;
    }
  [self fire:DCEventVoiceFound];
  if ([_pack isEqualToString:_loadedPack])
    {
      [self fire:DCEventLoadDone];
      return;
    }
  [self loadVoice];
}

- (void)loadVoice
{
  NSUInteger gen = ++_loadGeneration;
  NSString *pack = _pack;

  _loadedPack = nil;
  [_recognizer loadVoice:[_store pathOfPack:pack]
                detector:[_store pathOfSupportFile:@"silero_vad.onnx"]
              paragraphs:[_store pathOfSupportFile:@"tinypar.tpar"]
              completion:^(NSArray *langs, NSString *error) {
    (void)langs;
    if (gen != self->_loadGeneration)
      {
        return;
      }
    if (error != nil)
      {
        /* A voice that cannot be read is damaged: it is removed, so the
           offer to download it fetches it anew. */
        [self->_store removePack:pack error:NULL];
        [self rebuildLanguageMenu];
        [self alert:[NSString stringWithFormat:
                      NSLocalizedString(@"The %@ voice could not be read.", @"alert"),
                      [self languageName]]
             reason:error
               hint:NSLocalizedString(@"Download it again to use it.", @"alert")];
        [self fire:DCEventLoadFailed];
        return;
      }
    self->_loadedPack = pack;
    [self fire:DCEventLoadDone];
  }];
}

- (void)downloadVoice:(id)sender
{
  NSString *pack = _pack;

  (void)sender;
  if (![_machine handleEvent:DCEventUserDownload])
    {
      return;
    }
  [_prompt setProgress:0 text:@""];
  [self render];
  [_store installPack:pack
             progress:^(unsigned long long done, unsigned long long total) {
    NSString *text = DCFormatProgress(done, total,
      NSLocalizedString(@"%@ of %@ MB", @"download progress"), DecimalSeparator());
    [self->_prompt setProgress:total ? (double)done / total : 0 text:text];
  }
           completion:^(NSString *error) {
    if (error != nil)
      {
        [self fire:DCEventDownloadFailed];
        [self alert:[NSString stringWithFormat:
                      NSLocalizedString(@"The %@ voice could not be downloaded.", @"alert"),
                      [self languageName]]
             reason:error
               hint:NSLocalizedString(@"Check the connection to the Internet, then try again.", @"alert")];
        return;
      }
    [self rebuildLanguageMenu];
    [self fire:DCEventDownloadDone];
    [self loadVoice];
  }];
}

/* ---- dictating -------------------------------------------------------- */

- (IBAction)toggleDictation:(id)sender
{
  DCState s = [_machine state];

  (void)sender;
  if (![DCDictationMachine canPressButtonInState:s])
    {
      return;
    }
  if ([DCDictationMachine buttonEventInState:s] == DCEventUserCancel)
    {
      [self cancelIfPossible];
    }
  else if (s == DCStateReady)
    {
      [self startListening];
    }
  else if (s == DCStateListening)
    {
      [self stopListening];
    }
}

- (NSArray *)microphoneInput
{
  NSArray *input = [[NSUserDefaults standardUserDefaults] arrayForKey:kMicrophoneInputKey];

  return [input count] > 0 ? input : nil;
}

/* Played by a command of the system: NSSound stayed silent here. */
- (void)playCue
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSString *cue;

  if ([d objectForKey:kPlaySoundsKey] != nil && ![d boolForKey:kPlaySoundsKey])
    {
      return;
    }
  /* Not a fixed path: on Windows the System folder is wherever the download
     was unpacked. */
  cue = [[NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,
            NSSystemDomainMask, YES) firstObject]
          stringByAppendingPathComponent:kCueFile];
#ifdef _WIN32
  if (dc_play_sound(DCPath(cue)) != 0)
    {
      NSLog(@"Dictate: %@ could not be played", cue);
    }
#else
  const char *const *args;
  NSMutableArray *arguments = [NSMutableArray array];
  NSString *player = nil;
  NSTask *task;
  int i;

  args = dc_player_args(DCPath(cue));
  for (NSString *dir in [[[[NSProcessInfo processInfo] environment]
                           objectForKey:@"PATH"] componentsSeparatedByString:@":"])
    {
      NSString *p = [dir stringByAppendingPathComponent:
                      [NSString stringWithUTF8String:args[0]]];

      if ([[NSFileManager defaultManager] isExecutableFileAtPath:p])
        {
          player = p;
          break;
        }
    }
  if (player == nil)
    {
      NSLog(@"Dictate: no %s to play the sound with", args[0]);
      return;
    }
  for (i = 1; args[i] != NULL; i++)
    {
      [arguments addObject:[NSString stringWithUTF8String:args[i]]];
    }
  task = [NSTask new];
  [task setLaunchPath:player];
  [task setArguments:arguments];
  [task launch];
#endif
}

/* A new recording or file starts on an empty page; Undo brings the old
   text back. */
- (void)clearForNewText
{
  NSUInteger length = [[_text textStorage] length];

  if (length > 0)
    {
      [self replaceRange:NSMakeRange(0, length)
              withString:@""
              actionName:NSLocalizedString(@"Clear Text", @"undo action")];
    }
  [self beginInsertionAtEnd:YES];
}

/* The words go where the insertion point is, replacing what is
   selected, as if they were typed. */
- (void)beginInsertionAtEnd:(BOOL)atEnd
{
  NSTextStorage *ts = [_text textStorage];
  NSRange sel = [_text selectedRange];

  if (atEnd || sel.location > [ts length])
    {
      sel = NSMakeRange([ts length], 0);
    }
  _anchor = sel.location;
  _insertedLength = sel.length;
  _prefix = nil;
  [self replaceInserted:@"" final:@""];
}

/* Replaces the words inserted so far with `text`, of which the first
   `final` part is final and the rest still being heard. */
- (void)replaceInserted:(NSString *)text final:(NSString *)finalPart
{
  NSTextStorage *ts = [_text textStorage];
  NSMutableAttributedString *as;
  NSUInteger finalLength = [finalPart length];

  as = [[NSMutableAttributedString alloc] initWithString:text
                                              attributes:[self textAttributes:YES]];
  if ([text length] > finalLength)
    {
      [as setAttributes:[self textAttributes:NO]
                  range:NSMakeRange(finalLength, [text length] - finalLength)];
    }
  [ts beginEditing];
  [ts replaceCharactersInRange:NSMakeRange(_anchor, _insertedLength)
          withAttributedString:as];
  [ts endEditing];
  _insertedLength = [text length];
  [_text setSelectedRange:NSMakeRange(_anchor + _insertedLength, 0)];
  [_text scrollRangeToVisible:NSMakeRange(_anchor + _insertedLength, 0)];
  [self textDidChange:nil];
}

- (void)showDictatedText
{
  NSString *body = [_transcript text];
  NSString *finalPart;

  if (_prefix == nil && [body length] > 0)
    {
      NSString *s = [[_text textStorage] string];
      unichar before = _anchor > 0 ? [s characterAtIndex:_anchor - 1] : 0;

      _prefix = DCNeedsSpaceAfter(before, [_transcript startsJoined]) ? @" " : @"";
    }
  if ([body length] == 0)
    {
      [self replaceInserted:@"" final:@""];
      return;
    }
  finalPart = [_prefix stringByAppendingString:
                [body substringToIndex:[_transcript finalLength]]];
  [self replaceInserted:[_prefix stringByAppendingString:body] final:finalPart];
}

/* Lets Undo take back what was inserted, as one step. */
- (void)registerUndoOfInsertion:(NSString *)actionName
{
  NSRange r = NSMakeRange(_anchor, _insertedLength);
  NSUndoManager *um = [_text undoManager];

  if (r.length == 0 || um == nil)
    {
      return;
    }
  [[um prepareWithInvocationTarget:self] replaceRange:r
                                           withString:@""
                                           actionName:actionName];
  [um setActionName:actionName];
}

- (void)replaceRange:(NSRange)range withString:(NSString *)string actionName:(NSString *)name
{
  NSTextStorage *ts = [_text textStorage];
  NSString *old;
  NSUndoManager *um = [_text undoManager];

  if (NSMaxRange(range) > [ts length])
    {
      return;
    }
  old = [[ts string] substringWithRange:range];
  [[um prepareWithInvocationTarget:self] replaceRange:NSMakeRange(range.location, [string length])
                                           withString:old
                                           actionName:name];
  [um setActionName:name];
  [ts replaceCharactersInRange:range
          withAttributedString:[[NSAttributedString alloc] initWithString:string
                                                               attributes:[self textAttributes:YES]]];
  [_text setSelectedRange:NSMakeRange(range.location + [string length], 0)];
  [self textDidChange:nil];
}

- (void)startListening
{
  NSUInteger gen;
  DCRecognizer *rec = _recognizer;
  NSString *error = nil;
  __weak DCWindowController *weakSelf = self;

  if (![_machine handleEvent:DCEventUserToggle])
    {
      return;
    }
  gen = ++_sessionGeneration;
  _note = nil;
  [_transcript reset];
  /* Nothing is in the page yet: a start that fails must leave it as is. */
  _anchor = 0;
  _insertedLength = 0;
  _prefix = nil;
  [_recognizer startSessionWithLanguage:_language
                                 events:^(NSString *json) {
    DCWindowController *me = weakSelf;
    if (me == nil || gen != me->_sessionGeneration)
      {
        return;
      }
    [me->_transcript applyEventsJSON:json];
    [me showDictatedText];
  }
                             completion:^(NSString *err) {
    DCWindowController *me = weakSelf;
    if (me != nil && err != nil && gen == me->_sessionGeneration)
      {
        [me listeningFailed:err];
      }
  }];
  _microphone = [[DCMicrophone alloc]
    initWithInputArguments:[self microphoneInput]
                   samples:^(NSData *samples) { [rec pushSamples:samples]; }
                     level:^(float level) {
    DCWindowController *me = weakSelf;
    if (me != nil && gen == me->_sessionGeneration)
      {
        [me->_button setLevel:level];
      }
  }
                     ended:^(NSString *err) {
    [weakSelf microphoneEnded:err generation:gen];
  }];
  if (![_microphone start:&error])
    {
      [self listeningFailed:error];
      return;
    }
  [self clearForNewText];
  _listeningSince = [NSDate date];
  _clock = [NSTimer scheduledTimerWithTimeInterval:0.5
                                            target:self
                                          selector:@selector(clockTick:)
                                          userInfo:nil
                                           repeats:YES];
  [self playCue];
  [self render];
}

- (void)clockTick:(NSTimer *)timer
{
  (void)timer;
  [self renderStatus];
}

- (void)stopClock
{
  [_clock invalidate];
  _clock = nil;
}

- (void)stopListening
{
  if (![_machine handleEvent:DCEventUserToggle])
    {
      return;
    }
  [self stopClock];
  [_microphone stop];
  [self playCue];
  [self render];
}

/* The microphone has handed on everything it heard: after a stop, or
   because it ended by itself.  Either way the words heard so far are
   finished and kept. */
- (void)microphoneEnded:(NSString *)error generation:(NSUInteger)gen
{
  __weak DCWindowController *weakSelf = self;

  if (gen != _sessionGeneration)
    {
      return;
    }
  _microphone = nil;
  [self stopClock];
  /* Nobody pressed stop: the input ended by itself. */
  if ([_machine state] == DCStateListening)
    {
      [self playCue];
    }
  if (error != nil && [_machine state] == DCStateListening)
    {
      [self fire:DCEventCaptureFailed];
      [self alert:NSLocalizedString(@"The microphone stopped.", @"alert")
           reason:error
             hint:NSLocalizedString(@"The words heard until then are kept.", @"alert")];
    }
  [_recognizer finishSessionWithCompletion:^(NSString *json) {
    DCWindowController *me = weakSelf;
    if (me == nil || gen != me->_sessionGeneration)
      {
        return;
      }
    if (json != nil)
      {
        [me->_transcript applyEventsJSON:json];
      }
    [me->_transcript dropPartial];
    [me showDictatedText];
    [me registerUndoOfInsertion:NSLocalizedString(@"Dictation", @"undo action")];
    [me finishedWithText:[me->_transcript text]];
    if ([me->_machine state] == DCStateFinishing)
      {
        [me fire:DCEventFinishDone];
      }
  }];
}

- (void)finishedWithText:(NSString *)text
{
  if ([text length] == 0)
    {
      _note = NSLocalizedString(@"No words were heard.", @"status");
      _noteDate = [NSDate date];
      return;
    }
  if ([[NSUserDefaults standardUserDefaults] boolForKey:kCopyWhenDoneKey])
    {
      [self copyString:text];
      _note = NSLocalizedString(@"Copied. You can paste it anywhere.", @"status");
      _noteDate = [NSDate date];
    }
}

/* Listening could not start: no microphone, no ffmpeg, no session. */
- (void)listeningFailed:(NSString *)error
{
  _sessionGeneration++;
  [_microphone cancel];
  _microphone = nil;
  [_recognizer cancelSession];
  [self stopClock];
  [self replaceInserted:@"" final:@""];
  [self fire:DCEventCaptureFailed];
  [self alert:NSLocalizedString(@"Dictation could not start.", @"alert")
       reason:error
         hint:NSLocalizedString(@"Check that a microphone is connected and switched on.", @"alert")];
}

/* Escape: stops a download, drops a dictation and its words, or stops a
   file where it is. */
- (BOOL)cancelIfPossible
{
  DCState s = [_machine state];

  if (![DCDictationMachine canCancelInState:s])
    {
      return NO;
    }
  if (s == DCStateDownloading)
    {
      [_store cancel];
    }
  else if (s == DCStateListening)
    {
      _sessionGeneration++;
      [_microphone cancel];
      _microphone = nil;
      [self playCue];
      [_recognizer cancelSession];
      [self stopClock];
      [self replaceInserted:@"" final:@""];
    }
  else if (s == DCStateTranscribing)
    {
      [_queuedFiles removeAllObjects];
      _fileGeneration++;
      [_recognizer cancelFile];
      [self registerUndoOfInsertion:NSLocalizedString(@"Transcription", @"undo action")];
    }
  [self fire:DCEventUserCancel];
  return YES;
}

- (IBAction)cancelOperation:(id)sender
{
  (void)sender;
  [self cancelIfPossible];
}

/* ---- files ------------------------------------------------------------ */

- (IBAction)transcribeFile:(id)sender
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];

  (void)sender;
  [panel setTitle:NSLocalizedString(@"Transcribe Audio File", @"panel title")];
  [panel setAllowsMultipleSelection:NO];
  [panel setCanChooseDirectories:NO];
  if ([panel runModalForTypes:AudioTypes()] == NSOKButton)
    {
      [self transcribeFileAtPath:[[panel filenames] firstObject]];
    }
}

- (BOOL)takeDroppedFiles:(NSArray *)paths
{
  BOOL taken = NO;

  for (NSString *p in paths)
    {
      taken = [self transcribeFileAtPath:p] || taken;
    }
  return taken;
}

- (BOOL)transcribeFileAtPath:(NSString *)path
{
  NSUInteger gen;
  BOOL unspaced = DCLanguageIsUnspaced(_language);
  NSTextStorage *ts = [_text textStorage];
  __weak DCWindowController *weakSelf = self;

  if (path == nil)
    {
      return NO;
    }
  /* A file that comes while the voice is on its way, or while another
     file is transcribed, waits its turn. */
  if ([_machine state] != DCStateReady
      && [_machine state] != DCStateListening
      && [_machine state] != DCStateFinishing)
    {
      if (_queuedFiles == nil)
        {
          _queuedFiles = [NSMutableArray array];
        }
      [_queuedFiles addObject:path];
      return YES;
    }
  if (![_machine handleEvent:DCEventUserTranscribeFile])
    {
      NSBeep();
      return NO;
    }
  gen = ++_fileGeneration;
  _note = nil;
  _fileName = [[path lastPathComponent] copy];
  _fileFraction = 0;
  _fileText = @"";
  /* Files of one batch share the page, each in a paragraph of its own. */
  if (!_continuesBatch)
    {
      [self clearForNewText];
    }
  else if ([ts length] > 0 && ![[ts string] hasSuffix:@"\n"])
    {
      [self beginInsertionAtEnd:YES];
      [self replaceInserted:@"\n\n" final:@"\n\n"];
    }
  _continuesBatch = NO;
  [self beginInsertionAtEnd:YES];
  [_recognizer transcribeFile:path
                     language:_language
                       pieces:^(NSString *json, double fraction) {
    DCWindowController *me = weakSelf;
    NSString *text;
    if (me == nil || gen != me->_fileGeneration)
      {
        return;
      }
    text = DCAppendPieces(me->_fileText, json, unspaced);
    me->_fileText = text;
    me->_fileFraction = fraction;
    [me replaceInserted:text final:text];
    [me renderStatus];
  }
                   completion:^(NSString *error, BOOL cancelled) {
    DCWindowController *me = weakSelf;
    if (me == nil || gen != me->_fileGeneration || cancelled)
      {
        return;
      }
    [me registerUndoOfInsertion:NSLocalizedString(@"Transcription", @"undo action")];
    me->_continuesBatch = [me->_queuedFiles count] > 0;
    if (error != nil)
      {
        [me fire:DCEventFileFailed];
        [me alert:[NSString stringWithFormat:
                    NSLocalizedString(@"\u201c%@\u201d could not be transcribed.", @"alert"),
                    me->_fileName]
           reason:error
             hint:nil];
        return;
      }
    if ([me->_fileText length] == 0)
      {
        me->_note = NSLocalizedString(@"No words were heard.", @"status");
        me->_noteDate = [NSDate date];
      }
    [me fire:DCEventFileDone];
  }];
  [self render];
  return YES;
}

/* ---- the text --------------------------------------------------------- */

/* The text stays in Application Support, wherever the voices are kept. */
- (NSString *)textFilePath
{
  NSString *support = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory,
                                                           NSUserDomainMask, YES) firstObject];

  if (support == nil)
    {
      support = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support"];
    }
  return [support stringByAppendingPathComponent:@"Dictate/Text.txt"];
}

- (void)loadText
{
  NSString *saved = [NSString stringWithContentsOfFile:[self textFilePath]
                                              encoding:NSUTF8StringEncoding
                                                 error:NULL];

  if ([saved length] > 0)
    {
      [[_text textStorage] setAttributedString:
        [[NSAttributedString alloc] initWithString:saved
                                        attributes:[self textAttributes:YES]]];
      [_text setSelectedRange:NSMakeRange([saved length], 0)];
    }
  [self renderCount];
}

/* The text is kept between launches, as a note is. */
- (void)saveText
{
  NSString *path = [self textFilePath];

  [_saveTimer invalidate];
  _saveTimer = nil;
  [[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent]
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:NULL];
  [[[_text textStorage] string] writeToFile:path
                                 atomically:YES
                                   encoding:NSUTF8StringEncoding
                                      error:NULL];
}

- (void)textDidChange:(NSNotification *)n
{
  (void)n;
  [self renderCount];
  [_saveTimer invalidate];
  _saveTimer = [NSTimer scheduledTimerWithTimeInterval:kSaveDelay
                                                target:self
                                              selector:@selector(saveTextLater:)
                                              userInfo:nil
                                               repeats:NO];
}

- (void)saveTextLater:(NSTimer *)t
{
  (void)t;
  _saveTimer = nil;
  [self saveText];
}

- (void)copyString:(NSString *)s
{
  NSPasteboard *pb = [NSPasteboard generalPasteboard];

  [pb declareTypes:[NSArray arrayWithObject:NSStringPboardType] owner:nil];
  [pb setString:s forType:NSStringPboardType];
}

- (IBAction)copyAll:(id)sender
{
  NSString *s = [[_text textStorage] string];

  (void)sender;
  if ([s length] == 0)
    {
      return;
    }
  [self copyString:s];
  _note = NSLocalizedString(@"Copied. You can paste it anywhere.", @"status");
  _noteDate = [NSDate date];
  [self renderStatus];
  [self performSelector:@selector(renderStatus) withObject:nil afterDelay:kNoteSeconds + 0.1];
}

- (IBAction)clearText:(id)sender
{
  NSTextStorage *ts = [_text textStorage];

  (void)sender;
  if ([ts length] == 0 || ![DCDictationMachine canEditTextInState:[_machine state]])
    {
      return;
    }
  [self replaceRange:NSMakeRange(0, [ts length])
          withString:@""
          actionName:NSLocalizedString(@"Clear Text", @"undo action")];
}

- (IBAction)saveTextAs:(id)sender
{
  NSSavePanel *panel = [NSSavePanel savePanel];
  NSString *name = NSLocalizedString(@"Dictation", @"default file name");

  (void)sender;
  [panel setRequiredFileType:@"txt"];
  if ([panel runModalForDirectory:nil file:[name stringByAppendingPathExtension:@"txt"]] == NSOKButton)
    {
      NSError *e = nil;
      if (![[[_text textStorage] string] writeToFile:[panel filename]
                                          atomically:YES
                                            encoding:NSUTF8StringEncoding
                                               error:&e])
        {
          [self alert:NSLocalizedString(@"The text could not be saved.", @"alert")
               reason:[e localizedDescription]
                 hint:nil];
        }
    }
}

- (IBAction)toggleCopyWhenDone:(id)sender
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];

  (void)sender;
  [d setBool:![d boolForKey:kCopyWhenDoneKey] forKey:kCopyWhenDoneKey];
}

- (void)prepareToQuit
{
  if ([_machine state] == DCStateDownloading)
    {
      [_store cancel];
    }
  [_microphone cancel];
  _microphone = nil;
  [_recognizer cancelFile];
  [self saveText];
}

/* ---- alerts ----------------------------------------------------------- */

/* "the sound input ended" -> "The sound input ended." */
static NSString *
Sentence(NSString *s)
{
  if ([s length] == 0)
    {
      return @"";
    }
  s = [[[s substringToIndex:1] uppercaseString] stringByAppendingString:[s substringFromIndex:1]];
  if (![s hasSuffix:@"."])
    {
      s = [s stringByAppendingString:@"."];
    }
  return s;
}

/* What went wrong is told in a sheet on the window, one at a time: the
   message, then why, then what to do about it. */
- (void)alert:(NSString *)message reason:(NSString *)reason hint:(NSString *)hint
{
  NSMutableArray *info = [NSMutableArray array];

  if ([reason length] > 0)
    {
      [info addObject:Sentence(reason)];
    }
  if ([hint length] > 0)
    {
      [info addObject:hint];
    }
  if (_alerts == nil)
    {
      _alerts = [NSMutableArray array];
    }
  [_alerts addObject:[NSArray arrayWithObjects:message,
                       [info componentsJoinedByString:@" "], nil]];
  if ([_alerts count] == 1)
    {
      [self showNextAlert];
    }
}

- (void)showNextAlert
{
  NSArray *next = [_alerts firstObject];
  NSAlert *a;

  if (next == nil)
    {
      return;
    }
  a = [NSAlert new];
  [a setAlertStyle:NSWarningAlertStyle];
  [a setMessageText:[next objectAtIndex:0]];
  [a setInformativeText:[next objectAtIndex:1]];
  [a addButtonWithTitle:NSLocalizedString(@"OK", @"button")];
  [[self window] makeKeyAndOrderFront:self];
  [a beginSheetModalForWindow:[self window]
                modalDelegate:self
               didEndSelector:@selector(alertDidEnd:returnCode:contextInfo:)
                  contextInfo:NULL];
}

- (void)alertDidEnd:(NSAlert *)alert returnCode:(NSInteger)code contextInfo:(void *)context
{
  (void)alert;
  (void)code;
  (void)context;
  [[alert window] orderOut:self];
  if ([_alerts count] > 0)
    {
      [_alerts removeObjectAtIndex:0];
    }
  [self performSelector:@selector(showNextAlert) withObject:nil afterDelay:0];
}

/* ---- showing the state ----------------------------------------------- */

- (NSString *)dictationMenuTitle
{
  return [_machine state] == DCStateListening
    ? NSLocalizedString(@"Stop Dictating", @"menu")
    : NSLocalizedString(@"Start Dictating", @"menu");
}

- (BOOL)validateMenuItem:(NSMenuItem *)item
{
  SEL a = [item action];
  DCState s = [_machine state];

  if (a == @selector(toggleDictation:))
    {
      [item setTitle:[self dictationMenuTitle]];
      return [DCDictationMachine canToggleInState:s];
    }
  if (a == @selector(cancelOperation:))
    {
      return [DCDictationMachine canCancelInState:s];
    }
  if (a == @selector(transcribeFile:))
    {
      return [DCDictationMachine targetOfEvent:DCEventUserTranscribeFile inState:s] >= 0;
    }
  if (a == @selector(copyAll:) || a == @selector(saveTextAs:))
    {
      return [[_text textStorage] length] > 0;
    }
  if (a == @selector(clearText:))
    {
      return [[_text textStorage] length] > 0 && [DCDictationMachine canEditTextInState:s];
    }
  if (a == @selector(toggleCopyWhenDone:))
    {
      [item setState:[[NSUserDefaults standardUserDefaults] boolForKey:kCopyWhenDoneKey]
                       ? NSOnState : NSOffState];
      return YES;
    }
  return YES;
}

- (void)renderCount
{
  NSString *s = [[_text textStorage] string];
  NSUInteger n;

  if ([s length] == 0)
    {
      [_count setStringValue:@""];
    }
  else if (DCLanguageIsUnspaced(_language))
    {
      n = [[s stringByReplacingOccurrencesOfString:@"\n" withString:@""] length];
      [_count setStringValue:[NSString stringWithFormat:
        n == 1 ? NSLocalizedString(@"%lu character", @"count")
               : NSLocalizedString(@"%lu characters", @"count"), (unsigned long)n]];
    }
  else
    {
      n = WordCount(s);
      [_count setStringValue:[NSString stringWithFormat:
        n == 1 ? NSLocalizedString(@"%lu word", @"count")
               : NSLocalizedString(@"%lu words", @"count"), (unsigned long)n]];
    }
  [_copyAll setEnabled:[s length] > 0];
}

- (void)renderStatus
{
  DCState s = [_machine state];
  NSString *status = @"", *detail = @"";
  NSString *name = [self languageName];
  BOOL fresh = _note != nil && _noteDate != nil
    && -[_noteDate timeIntervalSinceNow] < kNoteSeconds;

  switch (s)
    {
    case DCStateNeedsVoice:
      status = NSLocalizedString(@"Almost ready", @"status");
      detail = [NSString stringWithFormat:
        NSLocalizedString(@"The %@ voice is downloaded once.", @"status"), name];
      break;
    case DCStateDownloading:
      status = NSLocalizedString(@"Downloading\u2026", @"status");
      detail = [NSString stringWithFormat:
        NSLocalizedString(@"The %@ voice is downloaded once.", @"status"), name];
      break;
    case DCStateLoading:
      status = NSLocalizedString(@"Getting ready\u2026", @"status");
      break;
    case DCStateReady:
      status = NSLocalizedString(@"Ready to dictate", @"status");
      detail = fresh ? _note : [NSString stringWithFormat:
        NSLocalizedString(@"Click the microphone and speak %@.", @"status"), name];
      break;
    case DCStateListening:
      status = NSLocalizedString(@"Listening\u2026", @"status");
      detail = [NSString stringWithFormat:
        NSLocalizedString(@"%@ \u00b7 Click the microphone to stop.", @"status"),
        DCFormatDuration(-[_listeningSince timeIntervalSinceNow])];
      break;
    case DCStateFinishing:
      status = NSLocalizedString(@"Finishing\u2026", @"status");
      break;
    case DCStateTranscribing:
      status = [NSString stringWithFormat:
        NSLocalizedString(@"Transcribing \u201c%@\u201d\u2026 %d %%", @"status"),
        _fileName, (int)(_fileFraction * 100)];
      break;
    default:
      break;
    }
  [_status setStringValue:status];
  [_detail setStringValue:detail];
  [_detail setTextColor:[NSColor disabledControlTextColor]];
  [_detail setToolTip:detail];
  [_detail setHidden:s == DCStateTranscribing];
  [_fileBar setHidden:s != DCStateTranscribing];
  [_fileBar setDoubleValue:_fileFraction];
}

- (void)renderPrompt
{
  DCLanguage *lang = [_catalog languageWithCode:_language];
  NSMutableArray *others = [NSMutableArray array];
  unsigned long long bytes = [_store bytesToInstallPack:_pack];
  NSString *message;

  for (DCLanguage *l in [_catalog languagesInPack:_pack])
    {
      if (![[l code] isEqualToString:_language]
          && ![[l baseCode] isEqualToString:[lang baseCode]])
        {
          [others addObject:LanguageName(l)];
        }
    }
  message = [NSString stringWithFormat:
    NSLocalizedString(@"Dictate understands you right here on this computer, so nothing you say leaves it. The voice is a one-time download of %@.", @"prompt"),
    DCFormatMegabytes(bytes, DecimalSeparator())];
  if ([others count] > 0)
    {
      message = [message stringByAppendingFormat:@" %@",
        [NSString stringWithFormat:NSLocalizedString(@"It also understands %@.", @"prompt"),
          ListOfNames(others)]];
    }
  [_prompt setTitle:[NSString stringWithFormat:
                      NSLocalizedString(@"Dictate needs the %@ voice", @"prompt"),
                      LanguageName(lang)]
            message:message];
  [_prompt setDownloading:[_machine state] == DCStateDownloading];
}

- (void)render
{
  DCState s = [_machine state];
  BOOL prompt = [DCDictationMachine showsVoicePromptInState:s];

  [_button setEnabled:[DCDictationMachine canPressButtonInState:s]];
  [_button setShowsStop:s == DCStateListening || s == DCStateTranscribing];
  [_button setShowsLevel:s == DCStateListening];
  [_languages setEnabled:[DCDictationMachine canChooseLanguageInState:s]];
  [_text setEditable:[DCDictationMachine canEditTextInState:s]];
  if (prompt)
    {
      [self renderPrompt];
    }
  if (prompt != ![_prompt isHidden])
    {
      [_prompt setHidden:!prompt];
      [_scroll setHidden:prompt];
      /* The text and its row wait until a voice is here. */
      [_count setHidden:prompt];
      [_copyAll setHidden:prompt];
      if (prompt)
        {
          [[self window] makeFirstResponder:[_prompt downloadButton]];
        }
      else
        {
          [[self window] makeFirstResponder:_button];
        }
    }
  [self renderStatus];
  [self renderCount];
}

@end
