// Copyright 2026 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.
#ifndef XUA_FEEDBACK_H_
#define XUA_FEEDBACK_H_

#include <stdint.h>

/* The reference timer is 32 bits, but the MCLK port timestamp is 16 bits.
 * Keep the signed timestamp differences used by asynchronous feedback. */
static inline uint64_t feedback_ticks(unsigned now, unsigned last, unsigned sample_rate,
                                      int high_speed, int use_ref_clock)
{
    int count = use_ref_clock ? (int)(now - last) : (int)(short)(now - last);
    return count * (high_speed ? 64ULL : 8ULL) * sample_rate;
}

/* Scale reference ticks to MCLK ticks, retaining fractional ticks across SOFs. */
static inline uint64_t feedback_scale(uint64_t ticks, uint64_t mul, uint64_t div, uint64_t &carry)
{
    carry += (ticks * mul) % div;
    uint64_t scaled = (ticks * mul) / div;
    if (carry >= div)
    {
        carry -= div;
        scaled++;
    }
    return scaled;
}

/* Convert a completed window to 16.16 samples per USB frame. The division
 * remainder belongs to the next window, not to the reference clock carry. */
static inline unsigned feedback_speed(int64_t counter, unsigned mclk, unsigned &remainder, int high_speed)
{
    counter += remainder;
    unsigned clocks = counter / mclk;
    remainder = counter % mclk;
    return clocks << (high_speed ? 3 : 6);
}

#endif
