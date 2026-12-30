cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)
project(test_i2s_src)

set(APP_HW_TARGET test_xs3_600.xn)

set(XMOS_SANDBOX_DIR ${CMAKE_CURRENT_LIST_DIR}/../../../..)

include(${CMAKE_CURRENT_LIST_DIR}/../../../examples/deps.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../test_deps.cmake)

set(APP_INCLUDES src ${CMAKE_CURRENT_LIST_DIR}/../shared)

set(COMMON_FLAGS -O3
                 -g
                 -DXUD_CORE_CLOCK=600
                 -fxscope
                 -DSIMULATION=1)

# Issue #607: stereo I2S (1 data line: frameCount 0..1) and 4-channel I2S
# (2 data lines: frameCount 0..1 and i = 0, 2).
set(APP_COMPILER_FLAGS_i2s_2ch ${COMMON_FLAGS}
                               -DNUM_USB_CHAN_IN=2
                               -DNUM_USB_CHAN_OUT=2
                               -DI2S_CHANS_DAC=2
                               -DI2S_CHANS_ADC=2)

set(APP_COMPILER_FLAGS_i2s_4ch ${COMMON_FLAGS}
                               -DNUM_USB_CHAN_IN=4
                               -DNUM_USB_CHAN_OUT=4
                               -DI2S_CHANS_DAC=4
                               -DI2S_CHANS_ADC=4)

# Issue #608: 4-channel I2S (2 ADC data lines) with I2S_DOWNSAMPLE_MONO_IN=1.
set(APP_COMPILER_FLAGS_i2s_4ch_mono_in ${COMMON_FLAGS}
                                       -DI2S_DOWNSAMPLE_MONO_IN=1
                                       -DNUM_USB_CHAN_IN=4
                                       -DNUM_USB_CHAN_OUT=4
                                       -DI2S_CHANS_DAC=4
                                       -DI2S_CHANS_ADC=4)

# Issue #609 (isolated from #607 via equal stimulus across all 8 TDM slots) and
# end-to-end 8-channel TDM with distinct per-slot stimulus (#607 + #609).
set(APP_COMPILER_FLAGS_tdm_8ch_equal ${COMMON_FLAGS}
                                     -DEQUAL_SLOT_STIMULUS=1
                                     -DXUA_PCM_FORMAT=XUA_PCM_FORMAT_TDM
                                     -DNUM_USB_CHAN_IN=8
                                     -DNUM_USB_CHAN_OUT=8
                                     -DI2S_CHANS_DAC=8
                                     -DI2S_CHANS_ADC=8)

set(APP_COMPILER_FLAGS_tdm_8ch ${COMMON_FLAGS}
                               -DXUA_PCM_FORMAT=XUA_PCM_FORMAT_TDM
                               -DNUM_USB_CHAN_IN=8
                               -DNUM_USB_CHAN_OUT=8
                               -DI2S_CHANS_DAC=8
                               -DI2S_CHANS_ADC=8)

XMOS_REGISTER_APP()
