cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)
project(xua_unit_tests)

set(XMOS_SANDBOX_DIR ${CMAKE_CURRENT_LIST_DIR}/../../..)

set(APP_HW_TARGET XK-EVK-XU316)
set(APP_DEPENDENT_MODULES "lib_xua"
                          "lib_unity")

set(APP_INCLUDES src)

set(APP_COMPILER_FLAGS -fcomment-asm
                       -Wall
                       -O2
                       -report
                       -g
                       -fxscope
                       -DUNITY_SUPPORT_64
                       -DUNITY_INCLUDE_DOUBLE
                       -DXUD_CORE_CLOCK=600
                       -DXUD_SERIES_SUPPORT=4
                       -DXASSERT_ENABLE_ASSERTIONS=0)

file(GLOB_RECURSE tests RELATIVE ${CMAKE_CURRENT_LIST_DIR} src/test_*.c)

foreach(test_file ${tests})
    get_filename_component(test_name ${test_file} NAME_WE)
    set(SOURCE_FILES_${test_name} ${test_file})

    # For HID tests only enable HID
    if(${test_file} MATCHES ".+hid.*")
        set(APP_COMPILER_FLAGS_${test_name} ${APP_COMPILER_FLAGS} -DHID_CONTROLS=1)
    endif()
endforeach()

# HID report descriptor header is shared between tests, so select the correct part
list(APPEND APP_COMPILER_FLAGS_test_hid -DUNIT_TEST_SIMPLE_REPORT)
list(APPEND APP_COMPILER_FLAGS_test_hid_multi_report -DUNIT_TEST_MULTI_REPORT)

# The feedback tests need the common flags, in particular UNITY_SUPPORT_64.
set(APP_COMPILER_FLAGS_test_feedback ${APP_COMPILER_FLAGS})

# Mixer config test uses the legacy (un-prefixed) mixer defines to check they are still honoured.
# XUA_MAX_MIX_COUNT > XUA_MIX_INPUTS to check default weight setup when there are more mixes than inputs
set(APP_COMPILER_FLAGS_test_mixer_config ${APP_COMPILER_FLAGS}
                                         -DMIXER=1
                                         -DMAX_MIX_COUNT=4
                                         -DMIX_INPUTS=2
                                         -DMIN_MIXER_VOLUME=0x8200
                                         -DXUA_MIN_MIXER_VOLUME=0x8300
                                         -DMAX_MIXER_VOLUME=0x0100
                                         -DVOLUME_RES_MIXER=0x0200
                                         -DOUT_VOLUME_AFTER_MIX=0
                                         -DIN_VOLUME_IN_MIXER=1
                                         -DIN_VOLUME_AFTER_MIX=0)

# Stream format descriptor test: three input and three output formats. In
# each direction the three alternate settings have different subslot sizes,
# and the three input resolutions are different. The input and output
# resolutions also differ for each alternate setting, so that a value taken
# from the other direction is detected.
#   Input:  32 bits in 4 bytes, 16 bits in 2 bytes, 24 bits in 3 bytes
#   Output: 24 bits in 4 bytes, 24 bits in 3 bytes, 16 bits in 2 bytes
set(APP_COMPILER_FLAGS_test_ep0_stream_formats ${APP_COMPILER_FLAGS}
                                               -DINPUT_FORMAT_COUNT=3
                                               -DOUTPUT_FORMAT_COUNT=3
                                               -DSTREAM_FORMAT_INPUT_1_RESOLUTION_BITS=32
                                               -DSTREAM_FORMAT_INPUT_2_RESOLUTION_BITS=16
                                               -DSTREAM_FORMAT_INPUT_3_RESOLUTION_BITS=24
                                               -DHS_STREAM_FORMAT_INPUT_3_SUBSLOT_BYTES=3
                                               -DSTREAM_FORMAT_OUTPUT_1_RESOLUTION_BITS=24
                                               -DSTREAM_FORMAT_OUTPUT_2_RESOLUTION_BITS=24
                                               -DHS_STREAM_FORMAT_OUTPUT_2_SUBSLOT_BYTES=3
                                               -DSTREAM_FORMAT_OUTPUT_3_RESOLUTION_BITS=16)

# Enable auto gen of test runners
set(LIB_UNITY_AUTO_TEST_RUNNER ON)

# Disable unity features that we dont use
set(LIB_UNITY_USE_FIXTURE OFF)
set(LIB_UNITY_USE_MEMORY OFF)

XMOS_REGISTER_APP()
