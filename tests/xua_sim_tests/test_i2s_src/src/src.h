// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* Minimal stub of `lib_src`'s 3x voice SRC interface (`src.h`) so `test_i2s_src`
 * tests `XUA_AudioHub()`'s delay-line indexing, phase sequencing, accumulator
 * lifecycle and ADC double-buffering directly, without depending on `lib_src`
 * or its FIR filter response. */

#ifndef _SRC_H_
#define _SRC_H_

#include <stdint.h>

#define SRC_FF3V_FIR_NUM_PHASES     (3)
#define SRC_FF3V_FIR_TAPS_PER_PHASE (24)

#if defined(__XC__)
extern const int32_t (*src_ff3v_fir_coefs_xc)[SRC_FF3V_FIR_TAPS_PER_PHASE];
#define src_ff3v_fir_coefs src_ff3v_fir_coefs_xc
#else
extern const int32_t (*src_ff3v_fir_coefs_c)[SRC_FF3V_FIR_TAPS_PER_PHASE];
#define src_ff3v_fir_coefs src_ff3v_fir_coefs_c
#endif

int64_t src_ds3_voice_add_sample(int64_t sum, int32_t data[],
                                 const int32_t coefs[], int32_t sample);

int64_t src_ds3_voice_add_final_sample(int64_t sum, int32_t data[],
                                       const int32_t coefs[], int32_t sample);

int32_t src_us3_voice_input_sample(int32_t data[], const int32_t coefs[],
                                   int32_t sample);

int32_t src_us3_voice_get_next_sample(int32_t data[], const int32_t coefs[]);

#endif // _SRC_H_
