cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)
project(test_i2s_loopback)

set(APP_HW_TARGET xk-audio-216-mc.xn)

set(XMOS_SANDBOX_DIR ${CMAKE_CURRENT_LIST_DIR}/../../../..)

include(${CMAKE_CURRENT_LIST_DIR}/../../../examples/deps.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../test_deps.cmake)

set(APP_INCLUDES src)

set(COMMON_FLAGS -O3
                 -g
                 -lflash
                 -DXUD_CORE_CLOCK=600
                 -fxscope
                 -DSIMULATION=1)

# One build configuration for each combination of parameters that
# i2s_loopback_params.json gives, named as test_i2s_loopback.py names it
include(${CMAKE_CURRENT_LIST_DIR}/../test_params.cmake)
test_params_configs(configs ${CMAKE_CURRENT_LIST_DIR}/../i2s_loopback_params.json ${PROJECT_NAME})

foreach(config IN LISTS configs)
    set(channel_count ${configs_${config}_channel_count})
    set(EXTRA_FLAGS "")
    if(configs_${config}_i2s_role STREQUAL slave)
        list(APPEND EXTRA_FLAGS -DCODEC_MASTER=1)
    endif()
    if(configs_${config}_pcm_format STREQUAL tdm)
        list(APPEND EXTRA_FLAGS -DXUA_PCM_FORMAT=XUA_PCM_FORMAT_TDM)
    endif()
    if(configs_${config}_tile STREQUAL same)
        list(APPEND EXTRA_FLAGS -DXUD_TILE=0)
    endif()

    set(APP_COMPILER_FLAGS_${config} ${COMMON_FLAGS} ${EXTRA_FLAGS}
                                     -DNUM_USB_CHAN_IN=${channel_count}
                                     -DNUM_USB_CHAN_OUT=${channel_count}
                                     -DI2S_CHANS_DAC=${channel_count}
                                     -DI2S_CHANS_ADC=${channel_count}
                                     -DDEFAULT_FREQ=${configs_${config}_sample_rate}
                                     -DXUA_I2S_N_BITS=${configs_${config}_word_length})
endforeach()

XMOS_REGISTER_APP()
