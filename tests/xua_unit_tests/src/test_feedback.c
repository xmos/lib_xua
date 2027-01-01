// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.
#include "xua_unit_tests.h"
#include "xud.h"

extern XUD_BusSpeed_t g_curUsbSpeed;
void GetADCCounts(unsigned samFreq, int *min, int *mid, int *max);

static void check_packet_counts(XUD_BusSpeed_t speed, unsigned rate, int low, int nominal, int high)
{
    int min, mid, max;
    XUD_BusSpeed_t saved = g_curUsbSpeed;
    g_curUsbSpeed = speed;
    GetADCCounts(rate, &min, &mid, &max);
    g_curUsbSpeed = saved;
    TEST_ASSERT_EQUAL_INT(low, min);
    TEST_ASSERT_EQUAL_INT(nominal, mid);
    TEST_ASSERT_EQUAL_INT(high, max);
}

void test_feedback_packet_counts(void)
{
    /* Only an exact number of samples per USB frame allows one fewer. */
    check_packet_counts(XUD_SPEED_HS, 16000, 1, 2, 3);
    check_packet_counts(XUD_SPEED_HS, 44100, 5, 5, 6);
    check_packet_counts(XUD_SPEED_HS, 47999, 5, 5, 6);
    check_packet_counts(XUD_SPEED_HS, 48000, 5, 6, 7);
    check_packet_counts(XUD_SPEED_HS, 48001, 6, 6, 7);
    check_packet_counts(XUD_SPEED_HS, 768000, 95, 96, 97);
    check_packet_counts(XUD_SPEED_FS, 44100, 44, 44, 45);
    check_packet_counts(XUD_SPEED_FS, 48000, 47, 48, 49);
}

void test_feedback_timestamp_wrap(void)
{
    TEST_ASSERT_EQUAL_UINT64(12500ULL * 64 * 192000,
                             feedback_ticks_c_wrapper(12400, 0xffffff9c, 192000, 1, 1));
    TEST_ASSERT_EQUAL_UINT64(3072ULL * 64 * 48000,
                             feedback_ticks_c_wrapper(2972, 0xff9c, 48000, 1, 0));
    /* The port timestamp difference is signed even at the half-range boundary. */
    TEST_ASSERT_EQUAL_UINT64(-32768LL * 8 * 48000,
                             feedback_ticks_c_wrapper(0x8000, 0, 48000, 0, 0));
}

void test_feedback_reference_division(void)
{
    /* Include quotients either side of 2^32, wide user ratios and a
     * fractional carry that takes the result over a word boundary. */
    const uint64_t divisors[] = {1, 2, 320, 3125, 15625, UINT32_MAX, 0x100000001ULL};
    for (unsigned i = 0; i < sizeof(divisors) / sizeof(divisors[0]); ++i)
    {
        uint64_t d = divisors[i];
        uint64_t values[] = {0, d - 1, d, d + 1, (d << 32) - 1, d << 32, UINT64_MAX};
        for (unsigned j = 0; j < sizeof(values) / sizeof(values[0]); ++j)
        {
            uint64_t carry = d - 1;
            uint64_t expected = values[j] / d + (values[j] % d != 0);
            uint64_t result = feedback_scale_c_wrapper(values[j], 1, d, &carry);
            TEST_ASSERT_EQUAL_UINT64(expected, result);
            TEST_ASSERT_EQUAL_UINT64((values[j] % d + d - 1) % d, carry);
        }
    }
}

void test_feedback_signed_window(void)
{
    const unsigned mclk = 24576000;
    const int64_t values[] = {0, 1, -1, 24575999, -24575999, 24576000, -24576000,
                              (int64_t)mclk << 32, INT64_MAX, INT64_MIN};
    for (unsigned i = 0; i < sizeof(values) / sizeof(values[0]); ++i)
    {
        unsigned remainder = 0;
        unsigned speed = feedback_speed_c_wrapper(values[i], mclk, &remainder, 1);
        TEST_ASSERT_EQUAL_UINT32((unsigned)(values[i] / mclk) << 3, speed);
        TEST_ASSERT_EQUAL_UINT32((unsigned)(values[i] % mclk), remainder);
    }
}

/* Compare successive windows with the original 64-bit arithmetic. Start
 * with fresh remainders for each rate, as after a sample rate change. */
static void check_windows(unsigned rate, unsigned mclk, unsigned timer_hz,
                          unsigned mul, unsigned div, int hs)
{
    unsigned period = timer_hz / (hs ? 8000 : 1000);
    uint64_t carry = 0, expected_carry = 0;
    unsigned remainder = 0, expected_remainder = 0;
    unsigned time = UINT32_MAX - period / 2;
    for (unsigned window = 0; window < 3; ++window)
    {
        int64_t sum = 0, expected_sum = 0;
        for (unsigned i = 0; i < 128; ++i)
        {
            int jitter = (int)((i * 17 + window) % 41) - 20;
            unsigned count = period + jitter;
            unsigned last = time;
            time += count;
            uint64_t ticks = feedback_ticks_c_wrapper(time, last, rate, hs, mul != 0);
            uint64_t expected = (uint64_t)count * (hs ? 64 : 8) * rate;
            if (mul)
            {
                ticks = feedback_scale_c_wrapper(ticks, mul, div, &carry);
                expected_carry += (expected * mul) % div;
                expected = (expected * mul) / div;
                if (expected_carry >= div)
                {
                    expected_carry -= div;
                    ++expected;
                }
                TEST_ASSERT_EQUAL_UINT64(expected_carry, carry);
            }
            TEST_ASSERT_EQUAL_UINT64(expected, ticks);
            sum += ticks;
            expected_sum += expected;
        }
        expected_sum += expected_remainder;
        unsigned speed = feedback_speed_c_wrapper(sum, mclk, &remainder, hs);
        expected_remainder = expected_sum % mclk;
        TEST_ASSERT_EQUAL_UINT32((unsigned)(expected_sum / mclk) << (hs ? 3 : 6), speed);
        TEST_ASSERT_EQUAL_UINT32(expected_remainder, remainder);
    }
}

void test_feedback_reference_clock_windows(void)
{
    check_windows(44100, 22579200, 100000000, 3528, 15625, 0);
    check_windows(48000, 24576000, 100000000, 768, 3125, 0);
    check_windows(176400, 45158400, 98304000, 147, 320, 1);
    check_windows(192000, 49152000, 98304000, 1, 2, 1);
    check_windows(705600, 45158400, 98304000, 147, 320, 1);
    check_windows(768000, 49152000, 100000000, 1536, 3125, 1);
}

void test_feedback_mclk_windows(void)
{
    check_windows(44100, 22579200, 22579200, 0, 0, 0);
    check_windows(48000, 24576000, 24576000, 0, 0, 0);
    check_windows(88200, 45158400, 45158400, 0, 0, 1);
    check_windows(384000, 49152000, 49152000, 0, 0, 1);
}
