cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)

set(APP_INCLUDES src ${CMAKE_CURRENT_LIST_DIR}/../shared)
set(APP_COMPILER_FLAGS  -O2
                        -g
                        -report)

include(${CMAKE_CURRENT_LIST_DIR}/../../../examples/deps.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../test_deps.cmake)

set(XMOS_SANDBOX_DIR ${CMAKE_CURRENT_LIST_DIR}/../../../..)

project(test_dsd_bit_order)
set(APP_HW_TARGET XK-EVK-XU316)

XMOS_REGISTER_APP()
