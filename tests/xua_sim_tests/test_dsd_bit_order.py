# Copyright 2026-2027 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Check that the bits on the DSD lines of AudioHub are the bits it received.

Native: ALSA DSD_U32_BE (Linux commit d42472ecffd7), oldest byte first.
DoP: https://dsd-guide.com/dop-open-standard 1.1, sections 2 and 4.
The first bit in both formats is the MSB of the oldest payload byte.
"""
import json
from pathlib import Path

import pytest
import Pyxsim
from Pyxsim import testers


SYNC = f"{0x8137EC52:032b}"
PHASES = 32  # Stream starts in each format, 10 ns apart over one DSD clock period.
WORDS = 4    # Test words of 32 bits that follow the sync word.


class ChannelOffset(Exception):
    """The known fault only: some streams start one clock period early on the left line."""


class DsdReceiver(Pyxsim.SimThread):
    """Sample each data line on the rising clock edges while the gate is high."""

    def __init__(self, clock, data, gate, capture):
        self.clock = clock
        self.data = data
        self.gate = gate
        self.capture = capture

    def run(self):
        # Pyxsim runs this thread in a child process. Write one line for each
        # stream. A stream that the simulator does not complete has no line.
        sample = self.xsi.sample_port_pins
        with self.capture.open("w") as output:
            while True:
                self.wait_for_port_pins_change([self.gate])
                if not sample(self.gate):
                    continue
                lines = ["" for _ in self.data]
                while True:
                    self.wait_for_port_pins_change([self.clock, self.gate])
                    if not sample(self.gate):
                        break
                    if sample(self.clock):
                        lines = [bits + str(sample(pin)) for bits, pin in zip(lines, self.data)]
                print(json.dumps(lines), file=output, flush=True)


def reference(channel, first):
    """Bits in time order at the DAC, independent of the AudioHub word layout."""
    pattern = (b"\x00\x4b\xd3\x69", b"\xff\x5a\x3e\x96")[channel]
    return "".join(f"{byte ^ n:08b}" for n in range(first, first + WORDS) for byte in pattern)


# Both formats must start with the two lines aligned. Remove this mark with the correction.
@pytest.mark.xfail(strict=True, raises=ChannelOffset, reason="lib_xua #657")
def test_dsd_bit_order(options, capfd, tmp_path):
    testname = Path(__file__).stem
    binary = Path(__file__).parent / testname / "bin" / f"{testname}.xe"
    capture = tmp_path / "dsd.jsonl"
    receiver = DsdReceiver("tile[1]:XS1_PORT_1H", ["tile[1]:XS1_PORT_1F", "tile[1]:XS1_PORT_1G"],
                           "tile[1]:XS1_PORT_1I", capture)
    assert Pyxsim.run_on_simulator(
        binary,
        cmake=True,
        tester=testers.ComparisonTester(open(Path(__file__).parent / "pass.expect")),
        simthreads=[receiver],
        # Loop back the master clock, and the DSD clock for the start phase.
        simargs=["--max-cycles", "20000000", "--plugin", "LoopbackPort.dll",
                 "-port tile[1] XS1_PORT_1M 1 0 -port tile[1] XS1_PORT_1D 1 0 "
                 "-port tile[1] XS1_PORT_1H 1 0 -port tile[1] XS1_PORT_1J 1 0"],
        capfd=capfd,
        instTracing=options.enabletracing,
        vcdTracing=options.enablevcdtracing,
        # The receiver makes the simulation slow when many tests run at the
        # same time. With 16 words and 32 pytest workers, 600 s was too short.
        timeout=1800,
    )
    streams = [json.loads(line) for line in capture.read_text().splitlines()]
    assert len(streams) == 2 * PHASES

    late = []
    for index, lines in enumerate(streams):
        name = f"{('native', 'DoP')[index // PHASES]} start {index % PHASES}"
        starts = [bits.find(SYNC) for bits in lines]
        for channel, (bits, start) in enumerate(zip(lines, starts)):
            assert start >= 0, f"{name}, line {channel}: no sync word in {len(bits)} bits"
            # Compare by position after the sync word, without a second search.
            actual = bits[start + len(SYNC):][:WORDS * 32]
            expected = reference(channel, index % PHASES)
            wrong = [n for n, pair in enumerate(zip(actual, expected)) if pair[0] != pair[1]]
            assert len(actual) == len(expected) and not wrong, (
                f"{name}, line {channel}: {len(actual)} bits, first incorrect bit {wrong[:1]}")
        if starts[0] != starts[1]:
            late.append((name, starts[1] - starts[0]))

    if late and all(offset == 1 for _, offset in late):
        raise ChannelOffset("Right line one clock period late: " + ", ".join(name for name, _ in late))
    assert not late, f"Right minus left sync edges: {late}"
