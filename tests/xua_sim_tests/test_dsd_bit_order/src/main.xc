// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* Supply AudioHub with stereo words in place of the USB buffer. Start
 * native DSD and DoP at each phase of the DSD clock. Pyxsim samples the
 * DSD lines while the gate is high. */
#include <platform.h>
#include <xclib.h>
#include <stdlib.h>
#include <print.h>
#include "xua.h"
#include "dsd_support.h"
#include "audiohub_stimulus.h"

on tile[1]: buffered out port:32 p_dac[1] = {XS1_PORT_1A};
on tile[1]: buffered in port:32 p_adc[1] = {XS1_PORT_1B};
on tile[1]: buffered out port:32 p_lrclk = XS1_PORT_1C;
on tile[1]: in port p_mclk = XS1_PORT_1D;
on tile[1]: buffered out port:32 p_bclk = XS1_PORT_1E;
on tile[1]: out port p_gate = XS1_PORT_1I;
on tile[1]: in port p_dsd_clk_loop = XS1_PORT_1J;
on tile[1]: out port p_mclk_gen = XS1_PORT_1M;
on tile[1]: clock clk_bclk = XS1_CLKBLK_1;
on tile[1]: clock clk_mclk = XS1_CLKBLK_2;
on tile[1]: clock clk_mclk_gen = XS1_CLKBLK_3;

#define MCLK_MHZ    25
#define CLOCK_TICKS 32  /* DSD clock period (MCLK / 8) in 10 ns timer ticks */
#define WORDS       4   /* Words in each stream that Pyxsim checks */
#define DRAIN       4   /* More words to move the last test word to the pins */

/* DSD words have the oldest bit in the MSB: sync 81 37 ec 52, then the
 * bytes 00 4b d3 69 (left) and ff 5a 3e 96 (right), each XOR the word number. */
#define SYNC        0x8137ec52
#define LEFT        0x004bd369
#define RIGHT       0xff5a3e96

/* DoP: 16 DSD bits in 24-bit PCM, below a marker of 0x05 or 0xFA. */
#define DOP(marker, bits) (((marker) << 24) | (((bits) & 0xffff) << 8))

static void frame(chanend c, unsigned left, unsigned right)
{
    unsigned playback[NUM_USB_CHAN_OUT] = {left, right};
    unsigned capture[NUM_USB_CHAN_IN];
    audiohub_frame(c, playback, capture);
}

/* AudioHub starts the DSD clock, then requests the first frame of a stream.
 * It writes the first word to each data port after the reply. Open the
 * gate, then reply at a known time after a rising edge of the DSD clock. */
static void first_frame(chanend c, unsigned phase, unsigned left, unsigned right)
{
    unsigned playback[NUM_USB_CHAN_OUT] = {left, right};
    unsigned capture[NUM_USB_CHAN_IN];
    timer t;
    unsigned time;

    audiohub_request(c);
    p_gate <: 1;
    p_dsd_clk_loop when pinseq(0) :> void;
    p_dsd_clk_loop when pinseq(1) :> void;
    t :> time;
    t when timerafter(time + CLOCK_TICKS + phase) :> void;
    audiohub_reply(c, playback, capture);
}

/* A native DSD word is a little-endian load of four USB bytes. */
static void stream(chanend c, int dop, unsigned phase)
{
    if (dop)
    {
        first_frame(c, phase, DOP(0x05, SYNC >> 16), DOP(0x05, SYNC >> 16));
        frame(c, DOP(0xfa, SYNC), DOP(0xfa, SYNC));
    }
    else
    {
        first_frame(c, phase, byterev(SYNC), byterev(SYNC));
    }

    for (unsigned n = phase; n < phase + WORDS + DRAIN; ++n)
    {
        unsigned left = LEFT ^ (n * 0x01010101);
        unsigned right = RIGHT ^ (n * 0x01010101);
        if (dop)
        {
            frame(c, DOP(0x05, left >> 16), DOP(0x05, right >> 16));
            frame(c, DOP(0xfa, left), DOP(0xfa, right));
        }
        else
        {
            frame(c, byterev(left), byterev(right));
        }
    }
    p_gate <: 0;
}

static void generator(chanend c)
{
    configure_clock_rate(clk_mclk_gen, MCLK_MHZ, 1);
    configure_port_clock_output(p_mclk_gen, clk_mclk_gen);
    start_clock(clk_mclk_gen);
    p_gate <: 0;

    audiohub_set_rate(c, 88200);
    for (unsigned phase = 0; phase < CLOCK_TICKS; ++phase)
    {
        audiohub_start(c, DSD_MODE_NATIVE, 32);
        stream(c, 0, phase);
        audiohub_start(c, DSD_MODE_OFF, 24);
        frame(c, 0, 0);
    }

    audiohub_set_rate(c, 176400);
    for (unsigned phase = 0; phase < CLOCK_TICKS; ++phase)
    {
        /* 32 alternating markers start DoP. A frame without a marker stops it. */
        for (int i = 0; i < 16; ++i)
        {
            frame(c, DOP(0x05, 0x6969), DOP(0x05, 0x6969));
            frame(c, DOP(0xfa, 0x6969), DOP(0xfa, 0x6969));
        }
        stream(c, 1, phase);
        frame(c, 0, 0);
    }

    printstrln("PASS");
    _Exit(0);
}

int main(void)
{
    chan c;
    par
    {
        on tile[1]:
        {
            par
            {
                XUA_AudioHub(c, clk_mclk, clk_bclk, p_mclk, p_lrclk, p_bclk, p_dac, p_adc);
                generator(c);
            }
        }
    }
    return 0;
}
