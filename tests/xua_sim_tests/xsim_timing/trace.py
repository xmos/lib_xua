# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Stream xsim processor traces or VCD observations. No disassembly required."""

from dataclasses import dataclass
import re


@dataclass(frozen=True)
class Event:
    name: str
    tile: int
    thread: int | None
    pc: int
    tick: int
    paused: bool | None  # None for VCD, which does not report retries reliably.


# Match the simulator's scheduling fields, not the mnemonic or operands.
# A dual-issued pair has two records at the same cycle.
_ISSUE = re.compile(
    rb"tile\[(\d+)\]@(\d+)-([ P])-[DS]I \S*?([0-9a-fA-F]{8}) .* @(\d+)\s*$"
)


def processor_events(lines, locations):
    """Yield each attempt at the selected endpoints in xsim --trace-to output."""
    seen = False
    for line in lines:
        match = _ISSUE.match(line)
        if not match:
            continue
        seen = True
        tile, thread, status, pc, tick = match.groups()
        key = int(tile), int(pc, 16)
        if key in locations:
            yield Event(locations[key], key[0], int(thread), key[1], int(tick), status == b"P")
    if not seen:
        raise ValueError("No xsim processor records found")


_SIGNAL = re.compile(rb"\$var wire \d+ (\S+) tile\[(\d+)\]_INSTRUCTION_(PC|THREAD_ID) \$end")


def vcd_observations(lines, locations):
    """Yield PC changes in picoseconds, not completed transfers."""
    signals = {}
    scale = None
    lines = iter(lines)
    for line in lines:
        if line.strip() == b"$timescale":
            value, unit = next(lines).split()
            if unit not in (b"ps", b"ns"):
                raise ValueError(f"Unsupported xsim VCD timescale: {unit!r}")
            scale = int(value) * (1000 if unit == b"ns" else 1)
        elif match := _SIGNAL.fullmatch(line.rstrip()):
            signal, tile, kind = match.groups()
            signals[signal] = int(tile), kind
        elif line.startswith((b"$enddefinitions", b"$dumpvars")):
            break
    if not scale:
        raise ValueError("Missing VCD timescale")
    for tile, _ in locations:
        for kind in (b"PC", b"THREAD_ID"):
            if (tile, kind) not in signals.values():
                raise ValueError(f"Missing tile[{tile}] {kind.decode()} signal")

    threads = {}
    pending = []
    tick = 0
    for line in lines:
        if line.startswith(b"#"):
            # The thread ID can change after the PC at the same timestamp.
            for tile, pc in pending:
                yield Event(locations[tile, pc], tile, threads.get(tile), pc, tick, None)
            pending.clear()
            tick = int(line[1:]) * scale
        elif line.startswith(b"b"):
            value, signal = line.split()
            if signal not in signals:
                continue
            tile, kind = signals[signal]
            number = None if b"x" in value else int(value[1:], 2)
            if kind == b"THREAD_ID":
                threads[tile] = number
            elif (tile, number) in locations:
                pending.append((tile, number))
    for tile, pc in pending:
        yield Event(locations[tile, pc], tile, threads.get(tile), pc, tick, None)
