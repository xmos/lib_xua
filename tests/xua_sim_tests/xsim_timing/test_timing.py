# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.

from pathlib import Path
import shutil
import subprocess

import pytest

from . import endpoints, periods, processor_events, responses, timestamps, vcd_observations
from .endpoints import parse_endpoints


def test_inline_endpoints():
    def record(tile, label, pc, line=10):
        return (f"tile[{tile}], label: {label}, pc: {pc}, compilation dir: /tmp, "
                f"filename: ping.xc, line number: {line}, exists: {str(pc != '0x0').lower()}")

    lines = [record(0, "a,request", "0x18"), record(0, "b,request", "0x20"),
             record(1, "request", "0x0"), record(1, "reply", "0x18")]
    names = ["request", "reply"]
    assert parse_endpoints(lines, names) == {(0, 24): "request", (0, 32): "request", (1, 24): "reply"}
    with pytest.raises(ValueError, match="Missing.*request"):
        parse_endpoints(lines[2:], names)
    with pytest.raises(ValueError, match="share"):
        parse_endpoints(lines + [record(0, "reply", "0x18")], names)
    with pytest.raises(ValueError, match="Ambiguous"):
        parse_endpoints(lines + [record(0, "request", "0x30", 20)], names)
    # The same relative filename and line in another directory is another site.
    other = record(0, "request", "0x30").replace("compilation dir: /tmp", "compilation dir: /other")
    with pytest.raises(ValueError, match="Ambiguous"):
        parse_endpoints(lines + [other], names)


def test_shared_code():
    # A paused input on thread 1 is retried after thread 2 enters the same code.
    records = [
        b"tile[0]@1-P-DI w-p-.00080012 : ... @50\n",
        b"tile[0]@2- -DI w-p-.00080012 : ... @60\n",
        b"tile[0]@1- -DI w-p-.00080012 : ... @75\n",
        b"tile[0]@1- -SI w-p-.00080012 : ... @95\n",
    ]
    events = list(processor_events(records, {(0, 0x80012): "input"}))
    with pytest.raises(ValueError, match="Multiple producers"):
        timestamps(events, "input")
    assert timestamps(events, "input", thread=1) == [75, 95]
    assert timestamps(events, "input", thread=1, first_attempt=True) == [50, 95]
    assert timestamps(events, "input", thread=1, start=75, stop=95) == [75]
    assert timestamps(events, "input", thread=2) == [60]
    with pytest.raises(ValueError, match="Unfinished"):
        timestamps(events[:2], "input", thread=1)


def test_vcd_thread_change():
    lines = b"""$timescale
  1666 ps
$end
$var wire 32 p tile[0]_INSTRUCTION_PC $end
$var wire 8 t tile[0]_INSTRUCTION_THREAD_ID $end
$dumpvars
bxxxxxxxx t
$end
#20
b00000000000010000000000000010010 p
b00000011 t
#25
b00000000000010000000000000010100 p
""".splitlines()
    events = list(vcd_observations(lines, {(0, 0x80012): "a", (0, 0x80014): "b"}))
    assert [(e.name, e.thread, e.tick) for e in events] == [("a", 3, 33320), ("b", 3, 41650)]


def test_pairing():
    assert responses([1, 10], [2, 4, 11, 15], per_request=2) == [3, 5]
    with pytest.raises(ValueError, match="replies"):
        responses([1, 10], [4])
    with pytest.raises(ValueError, match="outstanding"):
        responses([1, 10], [11, 15])
    with pytest.raises(ValueError, match="out of order"):
        responses([1, 10], [4, 9])
    with pytest.raises(ValueError, match="increasing"):
        periods([2, 1])


@pytest.mark.skipif(not shutil.which("xta"), reason="XTA is not installed")
def test_ping(tmp_path):
    source = Path(__file__).parent / "examples" / "ping.xc"
    xe = tmp_path / "ping.xe"
    subprocess.run(["xcc", "-O3", "-g", "-target=XK-EVK-XU316", source, "-o", xe],
                   check=True, timeout=60, cwd=tmp_path)
    locations = endpoints(xe, "request", "reply", "send", "ack")
    vcd = "-o ping.vcd -tile tile[0] -instructions -tile tile[1] -instructions"
    subprocess.run(["xsim", "--max-cycles", "200000", "--trace-to", "ping.trace",
                    "--vcd-tracing", vcd, xe], check=True, timeout=30, cwd=tmp_path)
    with (tmp_path / "ping.trace").open("rb") as trace:
        events = list(processor_events(trace, locations))
    requests = timestamps(events, "request")
    replies = timestamps(events, "reply")
    assert len(requests) == len(replies) == 3
    assert all(a < b < c for a, b, c in zip(timestamps(events, "send"), replies,
                                            timestamps(events, "ack"), strict=True))
    # The responder waits 100, 150 and 200 reference ticks (six cycles per tick).
    for cycles, delay in zip(responses(requests, replies), [600, 900, 1200], strict=True):
        assert delay <= cycles < delay + 100
    assert sum(e.paused for e in events if e.name == "reply") >= 3
    with (tmp_path / "ping.vcd").open("rb") as trace:
        observations = list(vcd_observations(trace, locations))
    assert {e.tile for e in observations} == {0, 1}
    with pytest.raises(ValueError, match="VCD"):
        timestamps(observations, "reply")
