// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

/* Bit-exact word formats shared between `main.xc` and `src_mock.xc`.
 *
 * Generator / I2S wire word (`SAMPLE` / `WIRE_FROM_SEQ`):
 *   bits [31:20] : 12-bit USB-rate frame number
 *   bits [19:16] : 4-bit channel tag
 *   bits [15:2]  : WIRE_MAGIC (0xa500)
 *   bits [1:0]   : high-rate phase (0 from generator / us3 phase 0; 1, 2 from us3)
 *
 * Reconstructed word returned by `src_ds3_voice_add_final_sample` (`DS3_WORD`):
 *   bits [31:20] : 12-bit high-rate stream index `seq0` of the window's phase-0 sample
 *   bits [19:16] : 4-bit channel tag
 *   bits [15:0]  : DS3_MAGIC (0x5a03) */

#ifndef _SRC_MOCK_H_
#define _SRC_MOCK_H_

#define BAD_SRC_SAMPLE      ((int32_t)0xdeadbeefu)

#define WIRE_MAGIC          0x0000a500u
#define WIRE_MAGIC_MASK     0x0000fffcu
#define DS3_MAGIC           0x00005a03u

#define SAMPLE(frame, ch) \
    (((((unsigned)(frame)) & 0xfffu) << 20) | ((((unsigned)(ch)) & 0xfu) << 16) | WIRE_MAGIC)

#define WIRE_FROM_SEQ(seq, ch) \
    ((((((unsigned)(seq)) / 3u) & 0xfffu) << 20) | \
     ((((unsigned)(ch)) & 0xfu) << 16) | \
     WIRE_MAGIC | \
     (((unsigned)(seq)) % 3u))

#define DS3_WORD(seq0, ch) \
    (((((unsigned)(seq0)) & 0xfffu) << 20) | ((((unsigned)(ch)) & 0xfu) << 16) | DS3_MAGIC)

#define DS3_VALID(word)     ((((unsigned)(word)) & 0xffffu) == DS3_MAGIC)
#define DS3_SEQ0(word)      ((((unsigned)(word)) >> 20) & 0xfffu)

#endif // _SRC_MOCK_H_
