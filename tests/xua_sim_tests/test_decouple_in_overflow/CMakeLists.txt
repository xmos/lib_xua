cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)
set(CMAKE_BUILD_TYPE "Debug" CACHE STRING "Enabling Debug mode" FORCE)
project(test_decouple_in_overflow)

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

foreach(sample_rate IN ITEMS 16000 44100 48000 96000 192000)
    set(APP_COMPILER_FLAGS_${sample_rate} ${COMMON_FLAGS}
                                       -DDEFAULT_FREQ=${sample_rate}
                                       )
endforeach()

set(APP_COMPILER_FLAGS_packed ${COMMON_FLAGS}
    -DDEFAULT_FREQ=48000 -DNUM_USB_CHAN_IN=1 -DHS_STREAM_FORMAT_INPUT_1_SUBSLOT_BYTES=3)

# Only the second input format has three-byte subslots. The buffering code
# must have the packing code for a subslot size that the first format does
# not use.
set(APP_COMPILER_FLAGS_packed_second_format ${COMMON_FLAGS}
    -DDEFAULT_FREQ=48000 -DNUM_USB_CHAN_IN=1 -DINPUT_FORMAT_COUNT=2 -DTEST_INPUT_FORMAT=2
    -DFS_STREAM_FORMAT_INPUT_1_SUBSLOT_BYTES=4
    -DSTREAM_FORMAT_INPUT_2_RESOLUTION_BITS=24
    -DHS_STREAM_FORMAT_INPUT_2_SUBSLOT_BYTES=3 -DFS_STREAM_FORMAT_INPUT_2_SUBSLOT_BYTES=3)

# Give each scenario its own target so pytest workers can build them in parallel.
foreach(config IN ITEMS 192000 packed)
    set(APP_COMPILER_FLAGS_${config}_armed ${APP_COMPILER_FLAGS_${config}} -DTEST_ARMED=1)
    set(APP_COMPILER_FLAGS_${config}_pending ${APP_COMPILER_FLAGS_${config}} -DTEST_PENDING=1)
endforeach()

XMOS_REGISTER_APP()
