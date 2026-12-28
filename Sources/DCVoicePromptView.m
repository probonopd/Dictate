/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCVoicePromptView.h"
#import "DCLayout.h"

static NSTextField *
Label(NSFont *font, NSColor *color)
{
  NSTextField *f = [[NSTextField alloc] initWithFrame:NSZeroRect];

  [f setEditable:NO];
  [f setSelectable:NO];
  [f setBezeled:NO];
  [f setBordered:NO];
  [f setDrawsBackground:NO];
  [f setFont:font];
  [f setTextColor:color];
  [f setAlignment:NSCenterTextAlignment];
  [[f cell] setWraps:YES];
  return f;
}

/* The height a label needs at a width, laid out as the text system
   wraps it. */
static CGFloat
HeightOf(NSTextField *f, CGFloat width)
{
  NSTextStorage *ts;
  NSLayoutManager *lm;
  NSTextContainer *tc;

  if ([[f stringValue] length] == 0)
    {
      return 0;
    }
  ts = [[NSTextStorage alloc] initWithString:[f stringValue]
                                  attributes:[NSDictionary dictionaryWithObject:[f font]
                                                                         forKey:NSFontAttributeName]];
  lm = [NSLayoutManager new];
  tc = [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(width, 1e7)];
  [tc setLineFragmentPadding:0];
  [lm addTextContainer:tc];
  [ts addLayoutManager:lm];
  [lm glyphRangeForTextContainer:tc];
  /* The cell draws with a little inset of its own. */
  return ceil(NSHeight([lm usedRectForTextContainer:tc])) + 4;
}

static CGFloat
ButtonWidth(NSButton *b)
{
  CGFloat w = [[b cell] cellSize].width + 2 * METRICS_BUTTON_TITLE_MIN_MARGIN;

  return ceil(MAX(METRICS_BUTTON_MIN_WIDTH, w));
}

@implementation DCVoicePromptView
{
  NSImageView *_icon;
  NSTextField *_title;
  NSTextField *_message;
  NSTextField *_error;
  NSButton *_download;
  NSProgressIndicator *_bar;
  NSTextField *_progressText;
  NSButton *_cancel;
  BOOL _downloading;
}

- (instancetype)initWithFrame:(NSRect)frame
{
  self = [super initWithFrame:frame];
  if (self == nil)
    {
      return nil;
    }
  _icon = [[NSImageView alloc] initWithFrame:NSZeroRect];
  [_icon setImage:[NSApp applicationIconImage]];
  [_icon setImageScaling:NSImageScaleProportionallyUpOrDown];
  [self addSubview:_icon];

  _title = Label([NSFont boldSystemFontOfSize:[NSFont systemFontSize]],
                 [NSColor controlTextColor]);
  _message = Label([NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
                   [NSColor controlTextColor]);
  _error = Label([NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
                 [NSColor colorWithCalibratedRed:0.75 green:0.1 blue:0.1 alpha:1]);
  [self addSubview:_title];
  [self addSubview:_message];
  [self addSubview:_error];

  _download = [[NSButton alloc] initWithFrame:NSZeroRect];
  [_download setBezelStyle:NSRoundedBezelStyle];
  [_download setTitle:NSLocalizedString(@"Download", @"button")];
  [_download setKeyEquivalent:@"\r"];
  [_download setTarget:self];
  [_download setAction:@selector(downloadPressed:)];
  [self addSubview:_download];

  _bar = [[NSProgressIndicator alloc] initWithFrame:NSZeroRect];
  [_bar setIndeterminate:NO];
  [_bar setMinValue:0];
  [_bar setMaxValue:1];
  [self addSubview:_bar];

  _progressText = Label([NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
                        [NSColor disabledControlTextColor]);
  [self addSubview:_progressText];

  _cancel = [[NSButton alloc] initWithFrame:NSZeroRect];
  [_cancel setBezelStyle:NSRoundedBezelStyle];
  [_cancel setTitle:NSLocalizedString(@"Cancel", @"button")];
  [_cancel setKeyEquivalent:@"\e"];
  [_cancel setTarget:self];
  [_cancel setAction:@selector(cancelPressed:)];
  [self addSubview:_cancel];

  [self setDownloading:NO];
  return self;
}

- (BOOL)isFlipped
{
  return YES;
}

- (NSButton *)downloadButton
{
  return _download;
}

- (void)downloadPressed:(id)sender
{
  (void)sender;
  [NSApp sendAction:_downloadAction to:_target from:self];
}

- (void)cancelPressed:(id)sender
{
  (void)sender;
  [NSApp sendAction:_cancelAction to:_target from:self];
}

- (void)setTitle:(NSString *)title message:(NSString *)message
{
  [_title setStringValue:title ? title : @""];
  [_message setStringValue:message ? message : @""];
  [self relayout];
}

- (void)setError:(NSString *)error
{
  [_error setStringValue:error ? error : @""];
  [self relayout];
}

- (void)setDownloading:(BOOL)downloading
{
  _downloading = downloading;
  [_download setHidden:downloading];
  [_bar setHidden:!downloading];
  [_progressText setHidden:!downloading];
  [_cancel setHidden:!downloading];
  if (!downloading)
    {
      [_bar setDoubleValue:0];
      [_progressText setStringValue:@""];
    }
  [self relayout];
}

- (void)setProgress:(double)fraction text:(NSString *)text
{
  [_bar setDoubleValue:fraction];
  [_progressText setStringValue:text ? text : @""];
}

- (void)setFrameSize:(NSSize)size
{
  [super setFrameSize:size];
  [self relayout];
}

/* Everything in one column, centered in the view, at most as wide as a
   comfortable line of text. */
- (void)relayout
{
  NSRect b = [self bounds];
  CGFloat width = MIN(DC_PROMPT_TEXT_WIDTH, NSWidth(b) - 2 * METRICS_CONTENT_SIDE_MARGIN);
  /* The text is measured narrower than the label, as the cell keeps a
     margin on each side. */
  CGFloat measure = width - 4;
  CGFloat x = floor(NSMidX(b) - width / 2);
  CGFloat titleH = HeightOf(_title, measure);
  CGFloat messageH = HeightOf(_message, measure);
  CGFloat errorH = HeightOf(_error, measure);
  CGFloat controlsH = METRICS_BUTTON_HEIGHT;
  CGFloat total, y;

  CGFloat iconH = DC_PROMPT_ICON_SIDE + METRICS_BUTTON_VERT_INTERSPACE;

  total = titleH + METRICS_TITLE_MESSAGE_GAP + messageH
    + (errorH > 0 ? METRICS_TITLE_MESSAGE_GAP + errorH : 0)
    + 2 * METRICS_BUTTON_VERT_INTERSPACE + controlsH;
  if (_downloading)
    {
      total += DC_STATUS_LINE_GAP + ceil([[_progressText font] defaultLineHeightForFont]);
    }
  /* In a small window the icon gives way, so the button stays in view. */
  [_icon setHidden:total + iconH > NSHeight(b)];
  if (![_icon isHidden])
    {
      total += iconH;
    }
  y = floor(MAX(0, (NSHeight(b) - total) / 2));

  if (![_icon isHidden])
    {
      [_icon setFrame:NSMakeRect(floor(NSMidX(b) - DC_PROMPT_ICON_SIDE / 2), y,
                                 DC_PROMPT_ICON_SIDE, DC_PROMPT_ICON_SIDE)];
      y += iconH;
    }
  [_title setFrame:NSMakeRect(x, y, width, titleH)];
  y += titleH + METRICS_TITLE_MESSAGE_GAP;
  [_message setFrame:NSMakeRect(x, y, width, messageH)];
  y += messageH;
  if (errorH > 0)
    {
      y += METRICS_TITLE_MESSAGE_GAP;
    }
  [_error setFrame:NSMakeRect(x, y, width, errorH)];
  y += errorH + 2 * METRICS_BUTTON_VERT_INTERSPACE;

  if (!_downloading)
    {
      CGFloat w = ButtonWidth(_download);
      [_download setFrame:NSMakeRect(floor(NSMidX(b) - w / 2), y, w, METRICS_BUTTON_HEIGHT)];
    }
  else
    {
      CGFloat cw = ButtonWidth(_cancel);
      CGFloat barW = width - cw - METRICS_BUTTON_HORIZ_INTERSPACE;
      CGFloat textH = ceil([[_progressText font] defaultLineHeightForFont]);

      [_bar setFrame:NSMakeRect(x, y + (METRICS_BUTTON_HEIGHT - DC_PROMPT_PROGRESS_HEIGHT) / 2,
                                barW, DC_PROMPT_PROGRESS_HEIGHT)];
      [_cancel setFrame:NSMakeRect(x + width - cw, y, cw, METRICS_BUTTON_HEIGHT)];
      [_progressText setFrame:NSMakeRect(x, y + METRICS_BUTTON_HEIGHT + DC_STATUS_LINE_GAP,
                                         barW, textH)];
    }
  [self setNeedsDisplay:YES];
}

@end
