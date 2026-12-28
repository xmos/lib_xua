# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Measurements in simulator ticks. Keep the workload's limits in the caller."""

from itertools import pairwise


def timestamps(events, name, *, tile=None, thread=None, start=0, stop=None, first_attempt=False):
    """Select completed operations in [start, stop), optionally timing from first issue."""
    result = []
    owner = None
    pending = {}
    for event in events:
        if event.name != name:
            continue
        if tile is not None and tile != event.tile:
            continue
        if thread is not None and thread != event.thread:
            continue
        if event.paused is None:
            raise ValueError("VCD PC changes do not identify completed operations")
        key = event.tile, event.thread, event.pc
        if event.paused:
            pending.setdefault(key, event.tick)
            continue
        issued = pending.pop(key, event.tick)
        if event.tick < start or (stop is not None and event.tick >= stop):
            continue
        if owner is not None and owner != (event.tile, event.thread):
            raise ValueError(f"Multiple producers for {name}; specify tile and thread")
        owner = event.tile, event.thread
        result.append(issued if first_attempt else event.tick)
    if stop is None and pending:
        raise ValueError(f"Unfinished {name} operation at tick {min(pending.values())}")
    if not result:
        raise ValueError(f"No completed {name} events in window")
    return result


def periods(ticks):
    """Return intervals for a strictly ordered series of timestamps."""
    if len(ticks) < 2:
        raise ValueError("Need at least two events to measure a period")
    intervals = [b - a for a, b in pairwise(ticks)]
    if min(intervals) <= 0:
        raise ValueError("Expected increasing timestamps")
    return intervals


def responses(requests, replies, *, per_request=1):
    """Time each request to its last reply, with no overlapping transactions."""
    if not requests or per_request < 1 or len(replies) != len(requests) * per_request:
        raise ValueError(f"{len(requests)} requests, {len(replies)} replies; expected {per_request} per request")
    elapsed = []
    for i, request in enumerate(requests):
        group = replies[i * per_request:(i + 1) * per_request]
        if group[0] < request or any(b <= a for a, b in pairwise(group)):
            raise ValueError(f"Replies out of order for request {i} at {request}")
        if i + 1 < len(requests) and group[-1] >= requests[i + 1]:
            raise ValueError(f"Request {i} at {request} still outstanding at {requests[i + 1]}")
        elapsed.append(group[-1] - request)
    return elapsed
