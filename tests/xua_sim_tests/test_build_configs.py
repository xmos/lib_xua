# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
from pathlib import Path

from test_i2s_loopback import PARAMS


def test_build_configs():
    """CMake declares the build configurations that test_i2s_loopback runs."""
    PARAMS.check_cmake(Path(__file__).parent / "test_params.cmake", tests=["test_i2s_loopback"])
