# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
from pathlib import Path

from test_i2s_loopback import PARAMS


def test_build_configs():
    """The copy of test_params.cmake gives the configurations that TestParams gives.

    This checks the output of the CMake function for test_i2s_loopback. It does
    not configure the project.
    """
    PARAMS.check_cmake(Path(__file__).parent / "test_params.cmake", ["test_i2s_loopback"])
