# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Simulator integration tests for XUA_AudioHub()'s AUD_TO_USB_RATIO=3 SRC
plumbing. Build the test binaries before running pytest, e.g. from
``tests/xua_sim_tests/test_i2s_src``:

    cmake -G "Unix Makefiles" -B build
    xmake -C build -j
"""

from pathlib import Path
import shutil
import subprocess
import pytest
import Pyxsim
from Pyxsim import testers


@pytest.mark.parametrize(
    "config",
    [
        pytest.param(
            "i2s_2ch",
            marks=pytest.mark.xfail(strict=True, raises=AssertionError, reason="Issue #607"),
        ),
        pytest.param(
            "i2s_4ch",
            marks=pytest.mark.xfail(strict=True, raises=AssertionError, reason="Issue #607"),
        ),
        pytest.param(
            "i2s_4ch_mono_in",
            marks=pytest.mark.xfail(strict=True, raises=AssertionError, reason="Issue #608"),
        ),
        pytest.param(
            "tdm_8ch_equal",
            marks=pytest.mark.xfail(strict=True, raises=AssertionError, reason="Issue #609"),
        ),
        pytest.param(
            "tdm_8ch",
            marks=pytest.mark.xfail(
                strict=True, raises=AssertionError, reason="Issues #607 and #609"
            ),
        ),
    ],
)
def test_i2s_src(config, options, capfd):
    test_dir = Path(__file__).parent
    testname = Path(__file__).stem
    binary = test_dir / testname / "bin" / config / f"{testname}_{config}.xe"
    if not binary.is_file():
        pytest.fail(f"Missing binary {binary}; build test_i2s_src before running pytest")

    tester = testers.ComparisonTester(open(test_dir / "pass.expect"))

    loopback_args = (
        "-port tile[0] XS1_PORT_1M 1 0 -port tile[0] XS1_PORT_1I 1 0 "
        + "-port tile[0] XS1_PORT_1N 1 0 -port tile[0] XS1_PORT_1J 1 0 "
        + "-port tile[0] XS1_PORT_1O 1 0 -port tile[0] XS1_PORT_1K 1 0 "
        + "-port tile[0] XS1_PORT_1P 1 0 -port tile[0] XS1_PORT_1L 1 0 "
        + "-port tile[0] XS1_PORT_1A 1 0 -port tile[0] XS1_PORT_1F 1 0 "
    )

    # 30 USB-rate frames = 90 high-rate I2S/TDM frames (~2.5M cycles at 600 MHz with divide=4).
    max_cycles = 4000000

    simargs = [
        "--max-cycles",
        str(max_cycles),
        "--plugin",
        "LoopbackPort.dll",
        loopback_args,
    ]

    result = Pyxsim.run_on_simulator_(
        str(binary),
        do_xe_prebuild=False,
        tester=tester,
        simargs=simargs,
        capfd=capfd,
        instTracing=options.enabletracing,
        vcdTracing=options.enablevcdtracing,
    )

    assert result


@pytest.mark.xfail(strict=True, raises=AssertionError, reason="Issue #608")
def test_tdm_mono_in_rejected(tmp_path):
    """I2S_DOWNSAMPLE_MONO_IN=1 with XUA_PCM_FORMAT_TDM and AUD_TO_USB_RATIO=3
    must be rejected at preprocessing time by xua_conf_default.h."""
    if shutil.which("xcc") is None:
        pytest.fail("xcc not found on PATH")
    test_dir = Path(__file__).resolve().parent
    repo_root = test_dir.parents[1]
    api_dir = repo_root / "lib_xua" / "api"
    app_src_dir = test_dir / "test_i2s_src" / "src"
    if not (api_dir / "xua_conf_default.h").is_file():
        pytest.fail(f"Missing {api_dir / 'xua_conf_default.h'}")

    probe = tmp_path / "probe.c"
    probe.write_text('#include "xua_conf.h"\n#include "xua_conf_default.h"\n')
    cmd = [
        "xcc",
        "-E",
        f"-I{app_src_dir}",
        f"-I{api_dir}",
        "-DI2S_DOWNSAMPLE_MONO_IN=1",
        "-DXUA_PCM_FORMAT=XUA_PCM_FORMAT_TDM",
        "-DNUM_USB_CHAN_IN=8",
        "-DNUM_USB_CHAN_OUT=8",
        "-DI2S_CHANS_DAC=8",
        "-DI2S_CHANS_ADC=8",
        str(probe),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 and "Mono I2S input downsampling" not in res.stderr:
        pytest.fail(f"Unexpected preprocessing failure:\n{res.stderr}")
    assert res.returncode != 0, "Expected #error for mono I2S downsampling in TDM mode"
    assert "Mono I2S input downsampling" in res.stderr
