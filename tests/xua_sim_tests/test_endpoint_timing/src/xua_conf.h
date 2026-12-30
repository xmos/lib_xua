// Copyright 2026 XMOS LIMITED.
// This Software is subject to the terms of the XMOS Public Licence: Version 1.

#define NUM_USB_CHAN_OUT     2
#define NUM_USB_CHAN_IN      2
#define I2S_CHANS_DAC        2
#define I2S_CHANS_ADC        2
#define MCLK_441             (512 * 44100)
#define MCLK_48              (512 * 48000)
/* MCLK divided by the 100 MHz reference clock. */
#define XUA_FB_REF_MUL_48    768
#define XUA_FB_REF_DIV_48    3125
#define XUA_FB_REF_MUL_44    3528
#define XUA_FB_REF_DIV_44    15625
#define MIN_FREQ             44100
#define MAX_FREQ             192000
#define XUA_XUD_TILE_NUM     0
#define XUA_AUDIO_IO_TILE_NUM 1
#define UAC_FORCE_FEEDBACK_EP 1
#define XUA_DFU_EN           0
#define VENDOR_STR           "XMOS"
#define VENDOR_ID            0x20B1
#define PRODUCT_STR_A2       "Endpoint timing test"
#define PID_AUDIO_2          2

/* Port assignments for the linked image only. */
#define PORT_MCLK_COUNT      XS1_PORT_16B
#define PORT_MCLK_IN_USB     XS1_PORT_1D
#define PORT_I2S_DAC0        PORT_I2S_DAC_DATA
#define PORT_I2S_ADC0        PORT_I2S_ADC_DATA
