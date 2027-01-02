// Copyright 2011-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.
#include "xua.h"
#if XUA_USB_EN
#include "xud.h"

extern XUD_BusSpeed_t g_curUsbSpeed;

/* USB Audio Data Formats 2.0, page 13. Only an integral number of samples
 * per USB frame or microframe permits one sample less than the nominal count. */
static inline void packet_counts(unsigned samFreq, unsigned framesPerSec, int *min, int *mid, int *max)
{
    const int samples = samFreq / framesPerSec;

    *min = samples - (samples * framesPerSec == samFreq);
    *mid = samples;
    *max = samples + 1;
}

void GetADCCounts(unsigned samFreq, int *min, int *mid, int *max)
{
    /* Keep the divisor constant in each path so xcc can replace division
     * with a multiply and a shift. */
    if (g_curUsbSpeed == XUD_SPEED_HS)
    {
        packet_counts(samFreq, 8000, min, mid, max);
    }
    else
    {
        packet_counts(samFreq, 1000, min, mid, max);
    }
}
#endif /* XUA_USB_EN */

