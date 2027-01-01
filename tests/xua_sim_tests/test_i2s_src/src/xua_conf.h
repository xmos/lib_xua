// Copyright 2026-2027 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.
#ifndef _XUA_CONF_H_
#define _XUA_CONF_H_

#define EXCLUDE_USB_AUDIO_MAIN
#define XUA_NUM_PDM_MICS        0
#define XUA_XUD_TILE_NUM        1
#define XUA_AUDIO_IO_TILE_NUM   0
#define XUA_MIXER_EN            0
#define XUA_DFU_EN              0

#define AUD_TO_USB_RATIO        3
#define DEFAULT_FREQ            16000
#define MIN_FREQ                16000
#define MAX_FREQ                16000
#define XUA_I2S_N_BITS          32

/* Use 1024 * fs so that with the 25 MHz simulator MCLK (`simulation.xc`),
 * `AudioHub` selects `divide = 4` (6.25 MHz BCLK), giving 8-channel TDM enough
 * single-core instruction headroom to avoid I2S port timing skids. */
#define MCLK_441                (1024 * 44100)
#define MCLK_48                 (1024 * 48000)

#define VENDOR_STR              "XMOS"
#define VENDOR_ID               0x20B1
#define PRODUCT_STR_A2          "Test device"
#define PRODUCT_STR_A1          "Test device"
#define PID_AUDIO_1             1
#define PID_AUDIO_2             2
#define AUDIO_CLASS             2
#define AUDIO_CLASS_FALLBACK    0
#define BCD_DEVICE              0x1234

#endif
