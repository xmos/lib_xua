cmake_minimum_required(VERSION 3.21)
include($ENV{XMOS_CMAKE_PATH}/xcommon.cmake)
project(test_endpoint_timing)

set(XMOS_SANDBOX_DIR ${CMAKE_CURRENT_LIST_DIR}/../../../..)
include(${CMAKE_CURRENT_LIST_DIR}/../../../examples/deps.cmake)
include(${CMAKE_CURRENT_LIST_DIR}/../../test_deps.cmake)

# Link the library main and the real XUD handlers for the internal Timing Analysis tool (XTA).
set(APP_HW_TARGET XK-EVK-XU316)
set(APP_INCLUDES src)
set(COMMON_FLAGS -O3 -g -DXUD_CORE_CLOCK=600 -fxscope)
set(APP_COMPILER_FLAGS_mclk ${COMMON_FLAGS} -DEXPECT_REF_CLOCK=0)
set(APP_COMPILER_FLAGS_ref ${COMMON_FLAGS} -DEXPECT_REF_CLOCK=1 -DXUA_FB_USE_REF_CLOCK=1)

XMOS_REGISTER_APP()
