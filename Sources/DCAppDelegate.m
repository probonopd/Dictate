/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCAppDelegate.h"
#import "DCVoiceCatalog.h"
#import "DCWindowController.h"

static NSMenuItem *
AddItem(NSMenu *menu, NSString *title, SEL action, NSString *key, id target)
{
  NSMenuItem *item = (NSMenuItem *)[menu addItemWithTitle:title
                                                   action:action
                                            keyEquivalent:key ? key : @""];
  [item setTarget:target];
  return item;
}

static NSMenu *
AddSubmenu(NSMenu *bar, NSString *title)
{
  NSMenu *menu = [[NSMenu alloc] initWithTitle:title];
  NSMenuItem *item = (NSMenuItem *)[bar addItemWithTitle:title
                                                  action:NULL
                                           keyEquivalent:@""];
  [bar setSubmenu:menu forItem:item];
  return menu;
}

@implementation DCAppDelegate
{
  DCWindowController *_controller;
}

- (void)buildMenus
{
  DCWindowController *c = _controller;
  NSMenu *bar = [[NSMenu alloc] initWithTitle:@"Dictate"];
  NSMenu *app, *file, *edit, *dictation, *window;
  NSMenuItem *item;

  app = AddSubmenu(bar, @"Dictate");
  AddItem(app, NSLocalizedString(@"About Dictate", @"menu"),
          @selector(orderFrontStandardAboutPanel:), nil, nil);
  [app addItem:[NSMenuItem separatorItem]];
  AddItem(app, NSLocalizedString(@"Hide Dictate", @"menu"), @selector(hide:), @"h", nil);
  AddItem(app, NSLocalizedString(@"Hide Others", @"menu"), @selector(hideOtherApplications:), nil, nil);
  AddItem(app, NSLocalizedString(@"Show All", @"menu"), @selector(unhideAllApplications:), nil, nil);
  [app addItem:[NSMenuItem separatorItem]];
  AddItem(app, NSLocalizedString(@"Quit Dictate", @"menu"), @selector(terminate:), @"q", nil);

  file = AddSubmenu(bar, NSLocalizedString(@"File", @"menu"));
  AddItem(file, NSLocalizedString(@"Transcribe Audio File...", @"menu"),
          @selector(transcribeFile:), @"o", c);
  [file addItem:[NSMenuItem separatorItem]];
  AddItem(file, NSLocalizedString(@"Save Text As...", @"menu"), @selector(saveTextAs:), @"S", c);
  [file addItem:[NSMenuItem separatorItem]];
  AddItem(file, NSLocalizedString(@"Close Window", @"menu"), @selector(performClose:), @"w", nil);

  edit = AddSubmenu(bar, NSLocalizedString(@"Edit", @"menu"));
  AddItem(edit, NSLocalizedString(@"Undo", @"menu"), @selector(undo:), @"z", nil);
  AddItem(edit, NSLocalizedString(@"Redo", @"menu"), @selector(redo:), @"Z", nil);
  [edit addItem:[NSMenuItem separatorItem]];
  AddItem(edit, NSLocalizedString(@"Cut", @"menu"), @selector(cut:), @"x", nil);
  AddItem(edit, NSLocalizedString(@"Copy", @"menu"), @selector(copy:), @"c", nil);
  AddItem(edit, NSLocalizedString(@"Paste", @"menu"), @selector(paste:), @"v", nil);
  AddItem(edit, NSLocalizedString(@"Select All", @"menu"), @selector(selectAll:), @"a", nil);
  [edit addItem:[NSMenuItem separatorItem]];
  AddItem(edit, NSLocalizedString(@"Copy All", @"menu"), @selector(copyAll:), @"C", c);
  AddItem(edit, NSLocalizedString(@"Clear Text", @"menu"), @selector(clearText:), nil, c);

  dictation = AddSubmenu(bar, NSLocalizedString(@"Dictation", @"menu"));
  AddItem(dictation, NSLocalizedString(@"Start Dictating", @"menu"),
          @selector(toggleDictation:), @"r", c);
  item = AddItem(dictation, NSLocalizedString(@"Cancel", @"menu"),
                 @selector(cancelOperation:), @".", c);
  (void)item;
  [dictation addItem:[NSMenuItem separatorItem]];
  AddItem(dictation, NSLocalizedString(@"Copy Text When Done", @"menu"),
          @selector(toggleCopyWhenDone:), nil, c);

  window = AddSubmenu(bar, NSLocalizedString(@"Window", @"menu"));
  AddItem(window, NSLocalizedString(@"Minimize", @"menu"), @selector(performMiniaturize:), @"m", nil);
  AddItem(window, NSLocalizedString(@"Zoom", @"menu"), @selector(performZoom:), nil, nil);
  [window addItem:[NSMenuItem separatorItem]];
  AddItem(window, @"Dictate", @selector(showMainWindow:), @"1", self);
  [window addItem:[NSMenuItem separatorItem]];
  AddItem(window, NSLocalizedString(@"Bring All to Front", @"menu"), @selector(arrangeInFront:), nil, nil);
  [NSApp setWindowsMenu:window];

  [NSApp setMainMenu:bar];
}

- (void)showMainWindow:(id)sender
{
  (void)sender;
  [[_controller window] makeKeyAndOrderFront:self];
}

- (void)applicationWillFinishLaunching:(NSNotification *)n
{
  NSString *path = [[NSBundle mainBundle] pathForResource:@"Voices" ofType:@"plist"];
  DCVoiceCatalog *catalog = [DCVoiceCatalog catalogWithContentsOfFile:path];

  (void)n;
  if (catalog == nil)
    {
      NSRunCriticalAlertPanel(@"Dictate", @"%@", @"OK", nil, nil,
        NSLocalizedString(@"The list of languages is missing from the application. Please install Dictate again.", @"alert"));
      exit(1);
    }
  _controller = [[DCWindowController alloc] initWithCatalog:catalog];
  [self buildMenus];
}

- (void)applicationDidFinishLaunching:(NSNotification *)n
{
  (void)n;
  [_controller showWindow:self];
}

/* An audio file opened with Dictate is transcribed, as soon as the
   voice is ready. */
- (BOOL)application:(NSApplication *)app openFile:(NSString *)path
{
  (void)app;
  return [_controller transcribeFileAtPath:path];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app
{
  (void)app;
  return YES;
}

- (void)applicationWillTerminate:(NSNotification *)n
{
  (void)n;
  [_controller prepareToQuit];
}

@end
