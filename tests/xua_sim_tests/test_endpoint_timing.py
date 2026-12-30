# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Check the USB audio endpoint task with the internal Timing Analysis tool (XTA)."""

from pathlib import Path
import shutil

import pytest
import Pyxsim
import Pyxta


# The computation time in ns on develop (3b52818b) with XTC Tools 15.3.1.
# Each limit is this time plus 5%. See test_endpoint_timing/README.rst.
BASELINE = {
    "mclk": {"control": 1208.3, "in": 308.3, "feedback": 658.3, "out": 500.0, "sof": 1141.7, "ordinary SOF": 433.3},
    "ref": {"control": 1241.7, "in": 308.3, "feedback": 641.7, "out": 508.3, "sof": 1708.3, "ordinary SOF": 991.7},
}


def endpoint_routes(binary, baseline):
    # The case labels can have several locations. The compiler generates the
    # select wait and XUD inlines the stall checks. Resolve them for this XE.
    limits = {name: int(time * 1.05) for name, time in baseline.items()}
    labels = [f"xua_ep_{name}" for name in limits if name != "ordinary SOF"]
    info = Pyxta.probe_loop(binary, "xua_ep_select", *labels, "xua_ep_update")
    wait, = {pc for op, pc in info.waits if op == "waiteu"}
    assert all(tile == 0 for tile, _ in info.labels)
    commands = ["config scale false", "config tasks tile[0] 4", "config startmode dual"]
    # Isochronous endpoints cannot stall. Supply a bound only for each
    # known stall check. Leave any other loop for the timing pass to check.
    for function in ("XUD_GetData_Select", "XUD_SetReady_In"):
        loops = {pc for trace, pc in info.unbounded if trace == function}
        if loops:
            pc, = loops
            commands.append(f"add loop {pc:#x} 1")

    names = []
    for name, limit in limits.items():
        label = "xua_ep_sof" if name == "ordinary SOF" else f"xua_ep_{name}"
        for (_, pc), site in sorted(info.labels.items()):
            if site == label:
                names.append(name)
                commands.extend([f"# {name}", f"analyze endpoints {pc:#x} {wait:#x}", f"set required - {limit} ns"])
                if name == "ordinary SOF":
                    commands.append("set exclusion - xua_ep_update")

    script = binary.with_suffix(".xta")
    script.write_text("\n".join(commands) + "\n")
    # The channel operations are in lib_xud, which has no endpoint names for
    # them. Permit their unknown times by instruction name.
    routes = Pyxta.check(binary, script, allowed_unknowns={"in", "int", "inct", "testct"}, timeout=300)
    assert any(route.unknowns for route in routes)
    maxima = {}
    for name, route in zip(names, routes, strict=True):
        maxima[name] = max(maxima.get(name, 0), route.worst_ns)
        assert route.worst_ns <= limits[name]
    assert maxima["ordinary SOF"] < maxima["sof"]
    return maxima


@pytest.mark.skipif(not shutil.which("xta"), reason="The internal Timing Analysis tool (XTA) is not installed")
@pytest.mark.parametrize("config", ["mclk", "ref"])
def test_endpoint_timing(config):
    name = Path(__file__).stem
    binary = Path(__file__).parent / name / "bin" / config / f"{name}_{config}.xe"
    Pyxsim.build(binary)
    print(f"{config} endpoint computation (ns): {endpoint_routes(binary, BASELINE[config])}")
