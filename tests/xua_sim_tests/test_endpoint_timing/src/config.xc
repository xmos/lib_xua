// Copyright 2026 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

#include "xua.h"

/* The timing routes require separate USB IN, OUT and feedback endpoints. */
#if !NUM_USB_CHAN_IN || !NUM_USB_CHAN_OUT || !UAC_FORCE_FEEDBACK_EP || XUA_SYNCMODE != XUA_SYNCMODE_ASYNC
#error Expected asynchronous duplex audio with explicit feedback
#endif

#if !defined(EXPECT_REF_CLOCK) || XUA_FB_USE_REF_CLOCK != EXPECT_REF_CLOCK
#error The feedback clock does not match the timing test configuration
#endif
