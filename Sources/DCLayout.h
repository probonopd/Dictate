/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 *
 * Dictate's own measures, built on the theme's in AppearanceMetrics.h.
 */

#import "AppearanceMetrics.h"

/* The window when first opened, and the smallest it may become. */
static const float DC_WINDOW_WIDTH = 560.0;
static const float DC_WINDOW_HEIGHT = 420.0;
static const float DC_WINDOW_MIN_WIDTH = 440.0;
static const float DC_WINDOW_MIN_HEIGHT = 320.0;

/* The microphone button: as wide as an alert's icon would be at the
   header's height, large enough to hit without looking. */
static const float DC_RECORD_SIDE = 56.0;
/* The ring around it that shows how loud the voice is. */
static const float DC_LEVEL_RING = 4.0;

/* The header holds the button, the two status lines and the language. */
static const float DC_STATUS_LINE_GAP = 2.0;
static const float DC_LANGUAGE_WIDTH = 180.0;
static const float DC_POPUP_HEIGHT = METRICS_TEXT_INPUT_FIELD_HEIGHT;

/* The text: a little larger than labels, as it is read at length. */
static const float DC_TEXT_FONT_SIZE = 14.0;
static const float DC_TEXT_INSET = 6.0;

/* The panel offering a voice. */
static const float DC_PROMPT_ICON_SIDE = METRICS_ICON_SIDE;
static const float DC_PROMPT_TEXT_WIDTH = 340.0;
static const float DC_PROMPT_PROGRESS_HEIGHT = 12.0;
