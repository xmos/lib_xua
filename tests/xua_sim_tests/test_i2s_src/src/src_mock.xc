// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* Stub implementation of the 3x voice SRC entry points called by `XUA_AudioHub()`
 * when `AUD_TO_USB_RATIO == 3`:
 *
 *   - Verifies that every `data[]` slice passed to `us3` / `ds3` has at least
 *     `SRC_FF3V_FIR_TAPS_PER_PHASE` (24) words (via XC bounds check on the last
 *     tap) and that the span of row addresses stays within `I2S_CHANS_DAC` rows
 *     for `us3` and `I2S_DOWNSAMPLE_CHANS_IN * 3` rows for `ds3`, deterministically
 *     catching out-of-bounds `delayLine` indexing (#608) even under
 *     `#pragma unsafe arrays` in `AudioHub_MainLoop`.
 *   - Encodes the phase index `0, 1, 2` in `src_ff3v_fir_coefs[p][0]` so each
 *     call checks that `XUA_AudioHub()` passed the right polyphase row.
 *   - Up-sampler (`us3`): `input_sample` requires `coefs[0] == 2`, records the
 *     tagged input word in `data[]`, and emits phase 0; `get_next_sample`
 *     requires `coefs[0] == 1` then `0` and emits `(data[0] & ~3) | phase`
 *     (`1` then `2`). Sharing `data[]` across channels (#607) overwrites
 *     `data[0]` with another channel's word.
 *   - Down-sampler (`ds3`): each phase `p` (`0, 1, 2`) has its own `data[]`
 *     (`i2sInDs3.delayLine[dsIndex][p]`). Accepts any constant integer high-rate
 *     sample offset `seq0` (so I2S's uniform 1-frame port lag is valid on its
 *     own), while requiring:
 *       1. `sum == 0` at phase 0, then unbroken `sum` tokens through phases 1
 *          and 2 for three consecutive high-rate samples `seq0, seq0+1, seq0+2`
 *          on the same channel `ch` (catching #609's mid-frame `sum` wipe and
 *          wrong polyphase ordering);
 *       2. `data[0]` from the previous USB-rate frame on the same `(dsIndex, p)`
 *          row carries the same `ch` and `prev_seq + 3 == cur_seq` (catching
 *          shared delay lines and dropped/duplicated frames).
 *     Returns `DS3_WORD(seq0, ch)` (encoding the window's starting high-rate
 *     sample index `seq0` so `checker()` can verify both inter-channel alignment
 *     and absolute pipeline latency), or `BAD_SRC_SAMPLE` on any contract
 *     violation. */

#include <stddef.h>
#include "xua_conf_full.h"
#include "src.h"
#include "src_mock.h"

#define SUM_MAGIC 0x5a00000000000000ULL

#define ROW_BYTES (SRC_FF3V_FIR_TAPS_PER_PHASE * sizeof(int32_t))
#define DS3_MAX_SPAN_BYTES \
    ((uintptr_t)(I2S_DOWNSAMPLE_CHANS_IN * SRC_FF3V_FIR_NUM_PHASES - 1) * ROW_BYTES)
#define US3_MAX_SPAN_BYTES \
    ((uintptr_t)(I2S_CHANS_DAC - 1) * ROW_BYTES)

static const int32_t coefs_table[SRC_FF3V_FIR_NUM_PHASES][SRC_FF3V_FIR_TAPS_PER_PHASE] = {
    {0},
    {1},
    {2},
};

unsafe {
    const int32_t (* unsafe src_ff3v_fir_coefs_c)[SRC_FF3V_FIR_TAPS_PER_PHASE] = coefs_table;
}
const int32_t (*src_ff3v_fir_coefs_xc)[SRC_FF3V_FIR_TAPS_PER_PHASE] = coefs_table;

static uintptr_t us3_min_addr = 0;
static uintptr_t us3_max_addr = 0;
static int us3_bounds_bad = 0;

static uintptr_t ds3_min_addr = 0;
static uintptr_t ds3_max_addr = 0;
static int ds3_bounds_bad = 0;

static inline uintptr_t row_addr(int32_t data[])
{
    uintptr_t addr;
    unsafe {
        const int32_t * unsafe p = data;
        addr = (uintptr_t)p;
    }
    return addr;
}

static inline int check_us3_row(int32_t data[])
{
    uintptr_t a = row_addr(data);
    if (us3_min_addr == 0 || a < us3_min_addr) {
        us3_min_addr = a;
    }
    if (a > us3_max_addr) {
        us3_max_addr = a;
    }
    if ((us3_max_addr - us3_min_addr) > US3_MAX_SPAN_BYTES ||
        ((a - us3_min_addr) % ROW_BYTES) != 0) {
        us3_bounds_bad = 1;
    }
    return !us3_bounds_bad;
}

static inline int check_ds3_row(int32_t data[])
{
    uintptr_t a = row_addr(data);
    if (ds3_min_addr == 0 || a < ds3_min_addr) {
        ds3_min_addr = a;
    }
    if (a > ds3_max_addr) {
        ds3_max_addr = a;
    }
    if ((ds3_max_addr - ds3_min_addr) > DS3_MAX_SPAN_BYTES ||
        ((a - ds3_min_addr) % ROW_BYTES) != 0) {
        ds3_bounds_bad = 1;
    }
    return !ds3_bounds_bad;
}

static inline void record_delay_line(int32_t data[], int32_t newest)
{
    /* Touch the final tap so XC verifies each slice is at least 24 words long. */
    data[SRC_FF3V_FIR_TAPS_PER_PHASE - 1] = data[0];
    data[0] = newest;
}

static inline int wire_valid(uint32_t w)
{
    return (w & WIRE_MAGIC_MASK) == WIRE_MAGIC && (w & 3u) < 3u;
}

static inline uint32_t wire_ch(uint32_t w)
{
    return (w >> 16) & 0xfu;
}

static inline uint32_t wire_seq(uint32_t w)
{
    return ((w >> 20) & 0xfffu) * 3u + (w & 3u);
}

static inline uint64_t make_sum_token(uint32_t step, uint32_t ch, uint32_t seq0)
{
    return SUM_MAGIC | ((uint64_t)step << 32) | ((uint64_t)ch << 16) | (uint64_t)seq0;
}

static inline int same_stream_as_prev(uint32_t prev, uint32_t cur)
{
    if (!wire_valid(prev)) {
        return 1;
    }
    return wire_ch(prev) == wire_ch(cur) && (wire_seq(prev) + 3u) == wire_seq(cur);
}

int32_t src_us3_voice_input_sample(int32_t data[], const int32_t coefs[], int32_t sample)
{
    uint32_t u = (uint32_t)sample;
    if (!check_us3_row(data) || coefs[0] != 2 || (u & 0xffffu) != WIRE_MAGIC) {
        record_delay_line(data, BAD_SRC_SAMPLE);
        return BAD_SRC_SAMPLE;
    }
    int32_t base = (int32_t)(u & ~3u);
    record_delay_line(data, base);
    return base;
}

int32_t src_us3_voice_get_next_sample(int32_t data[], const int32_t coefs[])
{
    int32_t c = coefs[0];
    uint32_t u = (uint32_t)data[0];
    if (!check_us3_row(data) || (c != 1 && c != 0) || (u & 0xffffu) != WIRE_MAGIC) {
        return BAD_SRC_SAMPLE;
    }
    uint32_t phase = (uint32_t)(2 - c); /* 1 on counter==1, 2 on counter==2 */
    return (int32_t)((u & ~3u) | phase);
}

int64_t src_ds3_voice_add_sample(int64_t sum, int32_t data[],
                                 const int32_t coefs[], int32_t sample)
{
    int row_ok = check_ds3_row(data);
    int32_t phase = coefs[0];
    uint32_t prev = (uint32_t)data[0];
    record_delay_line(data, sample);

    uint32_t u = (uint32_t)sample;
    if (!row_ok || !wire_valid(u) || !same_stream_as_prev(prev, u)) {
        return -1;
    }

    uint32_t ch = wire_ch(u);
    uint32_t seq = wire_seq(u);

    if (phase == 0) {
        if (sum != 0) {
            return -1;
        }
        return (int64_t)make_sum_token(1u, ch, seq);
    }
    if (phase == 1) {
        if (seq < 1u || (uint64_t)sum != make_sum_token(1u, ch, seq - 1u)) {
            return -1;
        }
        return (int64_t)make_sum_token(2u, ch, seq - 1u);
    }
    return -1;
}

int64_t src_ds3_voice_add_final_sample(int64_t sum, int32_t data[],
                                       const int32_t coefs[], int32_t sample)
{
    int row_ok = check_ds3_row(data);
    int32_t phase = coefs[0];
    uint32_t prev = (uint32_t)data[0];
    record_delay_line(data, sample);

    uint32_t u = (uint32_t)sample;
    if (!row_ok || phase != 2 || !wire_valid(u) || !same_stream_as_prev(prev, u)) {
        return (int64_t)(uint32_t)BAD_SRC_SAMPLE;
    }

    uint32_t ch = wire_ch(u);
    uint32_t seq = wire_seq(u);
    if (seq < 2u || (uint64_t)sum != make_sum_token(2u, ch, seq - 2u)) {
        return (int64_t)(uint32_t)BAD_SRC_SAMPLE;
    }

    return (int64_t)(int32_t)DS3_WORD(seq - 2u, ch);
}
