// Copyright 2026 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

#include <platform.h>
#include <xs1.h>

static void requester(chanend c)
{
    for (unsigned i = 0; i < 3; ++i)
    {
#pragma xta endpoint "request"
        outuint(c, i);
#pragma xta endpoint "reply"
        unsigned value = inuint(c);
#pragma xta endpoint "ack"
        outuint(c, value);
    }
}

static void responder(chanend c)
{
    timer t;
    for (unsigned i = 0; i < 3; ++i)
    {
#pragma xta endpoint "receive"
        unsigned value = inuint(c);
        unsigned now;
        t :> now;
        t when timerafter(now + 100 + 50 * i) :> void;
#pragma xta endpoint "send"
        outuint(c, value + 1);
#pragma xta endpoint "done"
        (void)inuint(c);
    }
}

int main(void)
{
    chan c;
    par
    {
        on tile[0]: requester(c);
        on tile[1]: responder(c);
    }
    return 0;
}
