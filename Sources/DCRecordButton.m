/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "DCRecordButton.h"
#import "DCLayout.h"

/* The red of a recording light. */
static NSColor *
RecordRed(CGFloat brightness)
{
  return [NSColor colorWithCalibratedRed:0.86 * brightness
                                   green:0.18 * brightness
                                    blue:0.16 * brightness
                                   alpha:1.0];
}

@implementation DCRecordButton
{
  /* Holding Space must not start and stop over and over.  X never marks
     a repeat as one, and repeats arrive as a release and a press at the
     same moment, so a press is a repeat when the key is still down or it
     comes with the time of the last release. */
  BOOL _keyDown;
  NSTimeInterval _lastKeyUp;
}

- (instancetype)initWithFrame:(NSRect)frame
{
  self = [super initWithFrame:frame];
  if (self != nil)
    {
      [self setBordered:NO];
      [self setButtonType:NSMomentaryChangeButton];
      [self setTitle:@""];
      [self setImagePosition:NSNoImage];
      [self setRefusesFirstResponder:NO];
    }
  return self;
}

- (BOOL)isOpaque
{
  return NO;
}

/* Buttons are flipped in this toolkit; the drawing below counts up. */
- (BOOL)isFlipped
{
  return NO;
}

- (void)setShowsStop:(BOOL)flag
{
  if (_showsStop != flag)
    {
      _showsStop = flag;
      [self setNeedsDisplay:YES];
    }
}

- (void)setShowsLevel:(BOOL)flag
{
  if (_showsLevel != flag)
    {
      _showsLevel = flag;
      _level = 0;
      [self setNeedsDisplay:YES];
    }
}

- (void)setLevel:(float)level
{
  /* The ring rises at once and falls slowly, as a meter's needle does,
     so a voice reads as steady light rather than flicker. */
  float next = level > _level ? level : _level * 0.7f + level * 0.3f;

  if (fabsf(next - _level) > 0.01f)
    {
      _level = next;
      [self setNeedsDisplay:YES];
    }
}

- (void)drawMicrophoneIn:(NSRect)face color:(NSColor *)color
{
  CGFloat r = NSWidth(face) / 2;
  NSPoint c = NSMakePoint(NSMidX(face), NSMidY(face));
  CGFloat w = r * 0.36, h = r * 0.62, top = c.y + r * 0.5;
  NSBezierPath *body = [NSBezierPath bezierPathWithRoundedRect:
    NSMakeRect(c.x - w / 2, top - h, w, h) xRadius:w / 2 yRadius:w / 2];
  NSBezierPath *holder = [NSBezierPath bezierPath];
  CGFloat holderY = top - h + w / 2 + r * 0.04;
  CGFloat holderR = w / 2 + r * 0.13;

  [color set];
  [body fill];
  [holder appendBezierPathWithArcWithCenter:NSMakePoint(c.x, holderY)
                                     radius:holderR
                                 startAngle:180
                                   endAngle:360];
  [holder moveToPoint:NSMakePoint(c.x, holderY - holderR)];
  [holder lineToPoint:NSMakePoint(c.x, c.y - r * 0.5)];
  [holder moveToPoint:NSMakePoint(c.x - w * 0.6, c.y - r * 0.5)];
  [holder lineToPoint:NSMakePoint(c.x + w * 0.6, c.y - r * 0.5)];
  [holder setLineWidth:MAX(1.5, r * 0.08)];
  [holder setLineCapStyle:NSRoundLineCapStyle];
  [holder stroke];
}

- (void)drawStopIn:(NSRect)face color:(NSColor *)color
{
  CGFloat side = NSWidth(face) * 0.3;
  NSRect sq = NSMakeRect(NSMidX(face) - side / 2, NSMidY(face) - side / 2, side, side);

  [color set];
  [[NSBezierPath bezierPathWithRoundedRect:sq xRadius:side * 0.15 yRadius:side * 0.15] fill];
}

- (void)drawRect:(NSRect)dirty
{
  NSRect b = [self bounds];
  CGFloat side = MIN(NSWidth(b), NSHeight(b));
  NSRect outer = NSMakeRect(NSMidX(b) - side / 2, NSMidY(b) - side / 2, side, side);
  NSRect face = NSInsetRect(outer, DC_LEVEL_RING, DC_LEVEL_RING);
  BOOL enabled = [self isEnabled];
  BOOL pressed = [[self cell] isHighlighted];
  BOOL red = _showsStop;
  CGFloat dim = pressed ? 0.85 : 1.0;
  NSGradient *g;
  NSBezierPath *circle = [NSBezierPath bezierPathWithOvalInRect:face];

  (void)dirty;
  if (_showsLevel)
    {
      NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:
        NSInsetRect(outer, DC_LEVEL_RING / 2, DC_LEVEL_RING / 2)];
      [[RecordRed(1.0) colorWithAlphaComponent:0.15 + 0.85 * _level] set];
      [ring setLineWidth:DC_LEVEL_RING];
      [ring stroke];
    }
  if (red)
    {
      g = [[NSGradient alloc] initWithStartingColor:RecordRed(1.05 * dim)
                                        endingColor:RecordRed(0.72 * dim)];
    }
  else
    {
      g = [[NSGradient alloc]
            initWithStartingColor:[NSColor colorWithCalibratedWhite:0.99 * dim alpha:1]
                      endingColor:[NSColor colorWithCalibratedWhite:0.80 * dim alpha:1]];
    }
  [g drawInBezierPath:circle angle:-90];
  /* A gloss on the upper half, as on glass. */
  {
    NSRect gloss = NSMakeRect(NSMinX(face) + NSWidth(face) * 0.18,
                              NSMidY(face) + NSHeight(face) * 0.02,
                              NSWidth(face) * 0.64, NSHeight(face) * 0.44);
    NSGradient *shine = [[NSGradient alloc]
      initWithStartingColor:[NSColor colorWithCalibratedWhite:1 alpha:red ? 0.10 : 0.0]
                endingColor:[NSColor colorWithCalibratedWhite:1 alpha:red ? 0.45 : 0.6]];
    [shine drawInBezierPath:[NSBezierPath bezierPathWithOvalInRect:gloss] angle:90];
  }
  [[NSColor colorWithCalibratedWhite:0.0 alpha:red ? 0.45 : 0.35] set];
  [circle setLineWidth:1.0];
  [circle stroke];
  if (_showsStop)
    {
      [self drawStopIn:face color:[NSColor whiteColor]];
    }
  else
    {
      [self drawMicrophoneIn:face
                       color:[NSColor colorWithCalibratedWhite:0.25 alpha:1]];
    }
  if (!enabled)
    {
      [[NSColor colorWithCalibratedWhite:0.93 alpha:0.55] set];
      [circle fill];
    }
  if ([[self window] firstResponder] == self && [[self window] isKeyWindow])
    {
      NSBezierPath *focus = [NSBezierPath bezierPathWithOvalInRect:
        NSInsetRect(face, -1.5, -1.5)];
      [[[NSColor selectedControlColor] colorWithAlphaComponent:0.8] set];
      [focus setLineWidth:METRICS_TEXT_INPUT_FOCUS_RING_WIDTH_TOP];
      [focus stroke];
    }
}

- (BOOL)acceptsFirstResponder
{
  return [self isEnabled];
}

- (BOOL)becomeFirstResponder
{
  [self setNeedsDisplay:YES];
  return YES;
}

- (BOOL)resignFirstResponder
{
  [self setNeedsDisplay:YES];
  return YES;
}

- (void)keyDown:(NSEvent *)event
{
  NSString *chars = [event charactersIgnoringModifiers];

  if ([chars isEqualToString:@" "] || [chars isEqualToString:@"\r"])
    {
      BOOL repeat = [event isARepeat] || _keyDown
        || [event timestamp] == _lastKeyUp;

      _keyDown = YES;
      if (!repeat)
        {
          [self performClick:self];
        }
      return;
    }
  [super keyDown:event];
}

- (void)keyUp:(NSEvent *)event
{
  NSString *chars = [event charactersIgnoringModifiers];

  if ([chars isEqualToString:@" "] || [chars isEqualToString:@"\r"])
    {
      _keyDown = NO;
      _lastKeyUp = [event timestamp];
      return;
    }
  [super keyUp:event];
}

@end
