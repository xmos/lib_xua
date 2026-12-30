# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Check the computation time of the sample interrupt with the internal Timing Analysis tool (XTA).

Then run the same executable in xsim and measure the response to each AudioHub request.
"""

from pathlib import Path
import shutil

import pytest
import Pyxsim
from Pyxsim import testers
import Pyxta

from sample_timing import check_sample_timing

# The channel operations of the sample interrupt. AudioHub is the other end of
# each one, and XTA does not know how long they wait. No other instruction can
# have an unknown time.
REQUEST = {"xua_decouple_request"}
PLAYBACK = {"out_underflow", "mixer_request", "xua_decouple_playback_word", "xua_decouple_playback_packed",
            "xua_decouple_playback_pad"}
NO_PLAYBACK = {"xua_decouple_handshake"}
CAPTURE = {"xua_decouple_capture_word", "xua_decouple_capture_packed", "xua_decouple_capture_discard"}

# The channel operations in each executable, and if it has GetADCCounts().
FIXTURES = {
    "test_decouple_out_underflow": (REQUEST | PLAYBACK | CAPTURE, True),
    "test_decouple_in_underflow": (REQUEST | NO_PLAYBACK | CAPTURE, True),
    "test_decouple_out_overflow": (REQUEST | PLAYBACK, False),
}

# The transfers of each sample, and the number of commands in each simulation.
TRANSFERS = {
    "test_decouple_out_underflow": dict(playback=True, capture=True, commands=11),
    "test_decouple_in_underflow": dict(playback=False, capture=True, commands=1),
    "test_decouple_out_overflow": dict(playback=True, capture=False, commands=0),
}


@pytest.mark.skipif(not shutil.which("xta"), reason="The internal Timing Analysis tool (XTA) is not installed")
@pytest.mark.parametrize("fixture", FIXTURES)
def test_decouple_timing(fixture, capfd, tmp_path):
    channel_operations, packet_counts = FIXTURES[fixture]
    directory = Path(__file__).parent / fixture
    binary = directory / "bin" / "timing" / f"{fixture}_timing.xe"
    Pyxsim.build(binary)

    # The analysis takes 30 s on an Apple M4 that has other work. The default is 90 s.
    routes = Pyxta.check(binary, directory / "timing.xta", allowed_unknowns=channel_operations, timeout=300)
    assert len(routes) == 1 + packet_counts and routes[0].unknowns
    if packet_counts:
        assert routes[1].description == "function: GetADCCounts" and not routes[1].unknowns
    for route in routes:
        print(f"{fixture}: {route.description}: {route.worst_ns} ns")

    # The constant seed of this executable makes the measured times repeatable.
    trace = tmp_path / "samples.trace"
    try:
        assert Pyxsim.run_on_simulator(
            binary,
            cmake=True,
            tester=testers.ComparisonTester(open("pass.expect")),
            simargs=["--max-cycles", "15000000", "--disable-symbols", "--trace-to", str(trace)],
            capfd=capfd,
            clean_before_build=False,
        )
        check_sample_timing(binary, trace, **TRANSFERS[fixture])
    finally:
        trace.unlink(missing_ok=True)
