// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.
#ifndef AUDIOHUB_STIMULUS_H
#define AUDIOHUB_STIMULUS_H

/* The decouple end of the channel to XUA_AudioHub(). A test can use these
 * functions in place of the USB buffer. AudioHub starts each transfer with
 * its underflow word. The reply is one frame of samples or one command. */
#include <xs1.h>
#include "xua.h"
#include "xua_commands.h"

/* Wait for the next request from AudioHub. Returns the underflow word. */
static inline unsigned audiohub_request(chanend c)
{
    return inuint(c);
}

/* Reply to a request with one frame. Get the frame that AudioHub captured. */
static inline void audiohub_reply(chanend c, const unsigned playback[], unsigned capture[])
{
#if (NUM_USB_CHAN_OUT > 0)
    for (int i = 0; i < NUM_USB_CHAN_OUT; i++)
    {
        outuint(c, playback[i]);
    }
#else
    outuint(c, 0);
#endif
    for (int i = 0; i < NUM_USB_CHAN_IN; i++)
    {
        capture[i] = inuint(c);
    }
}

/* Exchange one frame. Returns the underflow word. */
static inline unsigned audiohub_frame(chanend c, const unsigned playback[], unsigned capture[])
{
    unsigned underflow = audiohub_request(c);
    audiohub_reply(c, playback, capture);
    return underflow;
}

/* Each command returns when AudioHub is ready with the new configuration. */
static inline void audiohub_set_rate(chanend c, unsigned hz)
{
    audiohub_request(c);
    outct(c, XUA_AUDCTL_SET_SAMPLE_FREQ);
    outuint(c, hz);
    chkct(c, XS1_CT_END);
}

/* dsd_mode is one of the DSD_MODE values in dsd_support.h. */
static inline void audiohub_start(chanend c, unsigned dsd_mode, unsigned resolution)
{
    audiohub_request(c);
    outct(c, XUA_AUD_SET_AUDIO_START);
    outuint(c, dsd_mode);
    outuint(c, resolution);
    chkct(c, XS1_CT_END);
}

#endif // AUDIOHUB_STIMULUS_H
