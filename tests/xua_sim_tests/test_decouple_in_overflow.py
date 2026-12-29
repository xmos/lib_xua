# Copyright 2022-2027 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
import pytest
import Pyxsim
from Pyxsim import testers
from pathlib import Path


def do_test(options, capfd, config, tester):
    testname = Path(__file__).stem
    binary = Path(__file__).parent / testname / "bin" / str(config) / f"{testname}_{config}.xe"

    max_cycles = 15000000

    simargs = [
        "--max-cycles",
        str(max_cycles),
    ]

    return Pyxsim.run_on_simulator(
        binary,
        cmake=True,
        tester=tester,
        simargs=simargs,
        capfd=capfd,
        instTracing=options.enabletracing,
        vcdTracing=options.enablevcdtracing,
        clean_before_build=False,
    )


# TODO parameterise with:
# - usb bus speed
@pytest.mark.parametrize("sample_rate", [16000, 44100, 48000, 96000, 192000, "packed", "packed_second_format"])
def test_decouple_in_overflow(options, capfd, test_seed, sample_rate):
    source = Path(__file__)
    seed_hdr = source.with_suffix("") / "src" / "test_seed.h"
    seed_hdr.write_text(f"#define TEST_SEED ({test_seed})")
    with source.with_suffix(".expect").open() as expected:
        assert do_test(options, capfd, sample_rate, testers.ComparisonTester(expected, regexp=True))


@pytest.mark.parametrize("config", ["192000", "packed"])
@pytest.mark.parametrize("scenario", ["armed", "pending"])
def test_decouple_in_outstanding_packet(options, capfd, config, scenario):
    tester = testers.ComparisonTester(["End test", "PASS"])
    assert do_test(options, capfd, f"{config}_{scenario}", tester)
