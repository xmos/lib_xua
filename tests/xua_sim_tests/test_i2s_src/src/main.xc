// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* Simulator integration tests for `XUA_AudioHub()`'s 3x SRC plumbing
 * (`AUD_TO_USB_RATIO = 3`), using the lightweight `src.h` / `src_mock.xc` stub
 * rather than `lib_src` so only `lib_xua`'s delay-line indexing, polyphase
 * sequencing, accumulator lifecycle, and ADC double-buffering are under test:
 *
 *   - `i2s_2ch`, `i2s_4ch`: `SAMPLE(frame_count, ch)` per channel (issue #607).
 *   - `i2s_4ch_mono_in`: `I2S_DOWNSAMPLE_MONO_IN=1` with two ADC data lines;
 *     drives L == R on each wire (`SAMPLE(frame_count, wire * 2)`) so DAC
 *     up-sampling is unaffected by #607, isolating #608.
 *   - `tdm_8ch_equal`: `SAMPLE(frame_count, 0)` on all 8 TDM slots so DAC
 *     up-sampling is unaffected by #607, isolating #609.
 *   - `tdm_8ch`: `SAMPLE(frame_count, ch)` across all 8 TDM slots (#607 + #609). */

#include <platform.h>
#include <stdlib.h>
#include <timer.h>
#include "xua.h"
#include "xua_commands.h"
#include "audiohub_stimulus.h"
#include "src_mock.h"

#define DEBUG_UNIT MAIN
#include "debug_print.h"

#if I2S_WIRES_DAC == 1
on tile[XUA_AUDIO_IO_TILE_NUM] : buffered out port:32 p_i2s_dac[1] = {PORT_I2S_DAC0};
on tile[XUA_AUDIO_IO_TILE_NUM] : buffered in port:32  p_i2s_adc[1] = {PORT_I2S_ADC0};
#elif I2S_WIRES_DAC == 2
on tile[XUA_AUDIO_IO_TILE_NUM] : buffered out port:32 p_i2s_dac[2] = {PORT_I2S_DAC0, PORT_I2S_DAC1};
on tile[XUA_AUDIO_IO_TILE_NUM] : buffered in port:32  p_i2s_adc[2] = {PORT_I2S_ADC0, PORT_I2S_ADC1};
#else
#error Unsupported I2S_WIRES_DAC for test_i2s_src
#endif

buffered out port:32 p_lrclk = PORT_I2S_LRCLK;
buffered out port:32 p_bclk  = PORT_I2S_BCLK;
in port p_mclk_in            = PORT_MCLK_IN;

clock clk_audio_bclk = on tile[XUA_AUDIO_IO_TILE_NUM]: XS1_CLKBLK_1;
clock clk_audio_mclk = on tile[XUA_AUDIO_IO_TILE_NUM]: XS1_CLKBLK_2;

out port p_mclk_gen      = on tile[XUA_AUDIO_IO_TILE_NUM]: XS1_PORT_1A;
clock clk_audio_mclk_gen = on tile[XUA_AUDIO_IO_TILE_NUM]: XS1_CLKBLK_3;
void master_mode_clk_setup(void);

#ifndef EQUAL_SLOT_STIMULUS
#define EQUAL_SLOT_STIMULUS 0
#endif

#define INITIAL_SKIP_FRAMES 6
#define TOTAL_TEST_FRAMES   30

/* Expected high-rate sample pipeline lag `3 * frame_count - seq0` at `checker()`:
 *   - 4 high-rate samples on I2S before #609 (`seq0 = 3 * frame_count - 4`:
 *     1 USB transfer + 1 I2S port-buffer frame),
 *   - 6 high-rate samples on TDM and after #609 (`seq0 = 3 * frame_count - 6`:
 *     2 USB transfers).
 * Writing ADC samples to the wrong ping-pong buffer adds a full USB transfer
 * (3 high-rate samples, giving >= 7) and fails. */
#define MIN_PIPELINE_LAG_SAMPLES 4u
#define MAX_PIPELINE_LAG_SAMPLES 6u

static inline unsigned expected_channel_tag(unsigned ch)
{
#if I2S_DOWNSAMPLE_MONO_IN
    return ch & ~1u; /* Wire 0 carries tag 0 on L/R; wire 1 carries tag 2 on L/R. */
#elif EQUAL_SLOT_STIMULUS
    (void)ch;
    return 0;
#else
    return ch;
#endif
}

void generator(chanend c_checker, chanend c_out)
{
    unsigned frame_count = 0;
    unsigned playback[NUM_USB_CHAN_OUT];
    unsigned capture[NUM_USB_CHAN_IN];
    int fail = 1;

    while (1)
    {
        for (unsigned i = 0; i < NUM_USB_CHAN_OUT; i++)
        {
            playback[i] = SAMPLE(frame_count, expected_channel_tag(i));
        }
        audiohub_frame(c_out, playback, capture);

        fail = inuint(c_checker);

        for (unsigned i = 0; i < NUM_USB_CHAN_IN; i++)
        {
            outuint(c_checker, capture[i]);
        }

        if (frame_count == TOTAL_TEST_FRAMES)
        {
            /* Wait for checker() to validate the final frame before reporting. */
            fail = inuint(c_checker);
            if (!fail)
            {
                debug_printf("PASS\n");
            }
            outct(c_out, XUA_AUDCTL_SET_SAMPLE_FREQ);

            /* Wait for AudioHub to reach the next DoSampleTransfer() boundary
             * and deconfigure its ports before exit(0) (~123 us per TDM transfer
             * at 6.25 MHz BCLK). */
            delay_microseconds(300);
            exit(0);
        }

        frame_count++;
    }
}

void checker(chanend c_checker)
{
    unsigned x[NUM_USB_CHAN_IN];
    unsigned frame_count = 0;
    int last_seq0 = -1;
    int fail = 0;
    int fail_frame = -1, fail_ch = -1;
    unsigned fail_got = 0, fail_exp = 0;

    while (1) {
        outuint(c_checker, fail);

        for (unsigned i = 0; i < NUM_USB_CHAN_IN; i++) {
            x[i] = inuint(c_checker);
        }

        if (frame_count > INITIAL_SKIP_FRAMES) {
            unsigned min_seq0 = 3u * frame_count - MAX_PIPELINE_LAG_SAMPLES;
            unsigned max_seq0 = 3u * frame_count - MIN_PIPELINE_LAG_SAMPLES;
            unsigned seq0 = DS3_SEQ0(x[0]);

            if (!DS3_VALID(x[0])) {
                if (!fail) {
                    fail_frame = frame_count;
                    fail_ch = 0;
                    fail_got = x[0];
                    fail_exp = DS3_WORD(last_seq0 >= 0 ? (unsigned)(last_seq0 + 3) : min_seq0,
                                        expected_channel_tag(0));
                }
                fail = 1;
            } else if (seq0 < min_seq0 || seq0 > max_seq0) {
                if (!fail) {
                    fail_frame = frame_count;
                    fail_ch = 0;
                    fail_got = x[0];
                    fail_exp = DS3_WORD(seq0 < min_seq0 ? min_seq0 : max_seq0,
                                        expected_channel_tag(0));
                }
                fail = 1;
            } else if (last_seq0 >= 0 && seq0 != (unsigned)(last_seq0 + 3)) {
                if (!fail) {
                    fail_frame = frame_count;
                    fail_ch = 0;
                    fail_got = x[0];
                    fail_exp = DS3_WORD((unsigned)(last_seq0 + 3), expected_channel_tag(0));
                }
                fail = 1;
            }

            for (unsigned i = 0; i < NUM_USB_CHAN_IN; i++) {
                unsigned exp;
#if I2S_DOWNSAMPLE_MONO_IN
                if (i & 1u) {
                    /* Odd ADC channels bypass `src_ds3_voice` and carry the raw
                     * final high-rate sample (`seq0 + 2`) of the same 3-sample
                     * window on their wire. */
                    exp = WIRE_FROM_SEQ(seq0 + 2u, expected_channel_tag(i));
                } else
#endif
                {
                    exp = DS3_WORD(seq0, expected_channel_tag(i));
                }

                if (x[i] != exp) {
                    if (!fail) {
                        fail_frame = frame_count;
                        fail_ch = i;
                        fail_got = x[i];
                        fail_exp = exp;
                    }
                    fail = 1;
                }
            }
            last_seq0 = (int)seq0;
        }

        if (frame_count == TOTAL_TEST_FRAMES) {
            if (fail && fail_frame >= 0) {
                debug_printf("FAIL frame %d ch%d: got 0x%x, expected 0x%x\n",
                             fail_frame, fail_ch, fail_got, fail_exp);
            }
            outuint(c_checker, fail);
        }

        frame_count++;
    }
}

int main(void)
{
    chan c_checker;
    chan c_out;

    par
    {
        on tile[XUA_AUDIO_IO_TILE_NUM]:
        {
            par
            {
                XUA_AudioHub(c_out, clk_audio_mclk, clk_audio_bclk, p_mclk_in,
                             p_lrclk, p_bclk, p_i2s_dac, p_i2s_adc);
                generator(c_checker, c_out);
                checker(c_checker);
                master_mode_clk_setup();
            }
        }
    }

    return 0;
}
