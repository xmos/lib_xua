// Copyright 2026-2027 XMOS LIMITED.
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

/* LDIVU returns a word-sized quotient and remainder. Divide the high word
 * first so its remainder is strictly below the divisor, even when the
 * full quotient is wider than a word (normal for reference clock scaling). */
static inline uint64_t feedback_divmod(uint64_t value, unsigned divisor, unsigned &remainder)
{
    unsigned hi = value >> 32;
    unsigned quotient_hi = hi / divisor;
    hi -= quotient_hi * divisor;
    unsigned quotient_lo;
    asm("ldivu %0, %1, %2, %3, %4"
        : "=r"(quotient_lo), "=r"(remainder)
        : "r"(hi), "r"((unsigned)value), "r"(divisor));
    return ((uint64_t)quotient_hi << 32) | quotient_lo;
}

/* Scale reference ticks to MCLK ticks, retaining fractional ticks across SOFs. */
static inline uint64_t feedback_scale(uint64_t ticks, uint64_t mul, uint64_t div, uint64_t &carry)
{
    uint64_t product = ticks * mul;
    uint64_t scaled;
    /* The ratio is constant in the endpoint. Keep shifts and masks for
     * powers of two, and support user-defined divisors wider than a word. */
    if ((div & (div - 1)) == 0 || div > UINT32_MAX)
    {
        scaled = product / div;
        carry += product % div;
    }
    else
    {
        unsigned fraction;
        scaled = feedback_divmod(product, (unsigned)div, fraction);
        carry += fraction;
    }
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
    /* Port timestamp deltas can be negative. Divide the magnitude and
     * restore the signs of both results as for signed / and %. */
    uint64_t magnitude = counter < 0 ? 0ULL - (uint64_t)counter : (uint64_t)counter;
    unsigned clocks = (unsigned)feedback_divmod(magnitude, mclk, remainder);
    if (counter < 0)
    {
        clocks = 0u - clocks;
        remainder = 0u - remainder;
    }
    return clocks << (high_speed ? 3 : 6);
}

#endif
