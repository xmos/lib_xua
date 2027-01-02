# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Resolve named XC I/O endpoints in the linked image."""

from collections import defaultdict
import os.path
import re
import subprocess


_ENDPOINT = re.compile(
    r"tile\[(\d+)\], label: (.+?), pc: (0x[0-9a-fA-F]+), .*?"
    r"compilation dir: (.*?), filename: (.*), line number: (\d+), exists: (true|false)$"
)


def parse_endpoints(lines, names):
    """Return {(tile, pc): name} for the requested annotations only."""
    names = set(names)
    if not names:
        raise ValueError("Select at least one XTA endpoint")
    sites = defaultdict(set)
    locations = {}
    for line in lines:
        match = _ENDPOINT.match(line.rstrip())
        if not match:
            continue
        tile, label, pc, directory, source, number, exists = match.groups()
        # XTA prefixes inlined copies with their call context.
        name = label.rsplit(",", 1)[-1]
        if name not in names or exists == "false":
            continue
        # Relative filenames are only unique within their compilation directory.
        source = os.path.normpath(os.path.join(directory, source))
        sites[name].add((source, number))
        key = int(tile), int(pc, 16)
        other = locations.setdefault(key, name)
        if other != name:
            raise ValueError(f"{other} and {name} share tile[{tile}] {pc}")

    missing = names - sites.keys()
    if missing:
        raise ValueError(f"Missing XTA endpoints: {', '.join(sorted(missing))}")
    for name, sources in sites.items():
        if len(sources) > 1:
            raise ValueError(f"Ambiguous XTA endpoint {name}: {sorted(sources)}")
    return locations


def endpoints(xe, *names, xta="xta"):
    """Use the same .xe for this lookup and the simulator run."""
    result = subprocess.run(
        [xta, "--console-basic", "-load", xe, "-list", "endpoints", "-exit"],
        capture_output=True, text=True, timeout=90,
    )
    if result.returncode:
        raise RuntimeError(f"XTA failed for {xe}:\n{result.stdout}\n{result.stderr}")
    return parse_endpoints(result.stdout.splitlines(), names)
