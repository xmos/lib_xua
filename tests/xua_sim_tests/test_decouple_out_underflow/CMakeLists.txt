cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)
set(CMAKE_BUILD_TYPE "Debug" CACHE STRING "Enabling Debug mode" FORCE)
project(test_decouple_out_underflow)

set(APP_HW_TARGET XK-EVK-XU316)

set(XMOS_SANDBOX_DIR ${CMAKE_CURRENT_LIST_DIR}/../../../..)
include(${CMAKE_CURRENT_LIST_DIR}/../../../examples/deps.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../test_deps.cmake)

set(APP_INCLUDES src)

set(COMMON_FLAGS -O3
                 -g
                 -lflash
                 -DXUD_CORE_CLOCK=600
                 -fxscope
                 -DXUD_WEAK_API=1
                 -DDEBUG_PRINT_ENABLE=1
				 -DXASSERT_ENABLE_ASSERTIONS_MAIN=1
                 )

foreach(sample_rate IN ITEMS 48000 96000 192000)
    set(APP_COMPILER_FLAGS_${sample_rate} ${COMMON_FLAGS}
                                       -DDEFAULT_FREQ=${sample_rate}
                                       )
endforeach()

# The executable for test_decouple_timing.py. It has its own build, thus that
# test and the functional test at 192 kHz do not build one target at the same time.
set(APP_COMPILER_FLAGS_timing ${COMMON_FLAGS}
                              -DDEFAULT_FREQ=192000
                              -DTEST_SEED=1
                              )

# With this option the audio hub stops while no stream is active
set(APP_COMPILER_FLAGS_48000_low_power ${COMMON_FLAGS}
                                       -DDEFAULT_FREQ=48000
                                       -DXUA_LOW_POWER_NON_STREAMING=1
                                       )

# With DSD the audio hub gets PCM silence, not its underflow word, while no playback stream is active
set(APP_COMPILER_FLAGS_48000_dsd ${COMMON_FLAGS}
                                 -DDEFAULT_FREQ=48000
                                 -DDSD_CHANS_DAC=2
                                 -DPORT_DSD_DAC0=XS1_PORT_1F
                                 -DPORT_DSD_DAC1=XS1_PORT_1G
                                 -DPORT_DSD_CLK=XS1_PORT_1H
                                 )

# Both options: the last stream stops the audio hub, then capture starts alone
set(APP_COMPILER_FLAGS_48000_dsd_low_power ${APP_COMPILER_FLAGS_48000_dsd}
                                           -DXUA_LOW_POWER_NON_STREAMING=1
                                           )

XMOS_REGISTER_APP()
