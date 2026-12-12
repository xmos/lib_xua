# Copyright 2018-2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
from pathlib import Path
import pytest
import Pyxsim
from Pyxsim import testers


@pytest.fixture()
def test_file(request):
    return str(request.node.fspath)


# The combinations of parameters to run, and the name of the build configuration
# for each. test_i2s_loopback/CMakeLists.txt declares the builds from the same
# file, which also leaves out the combinations that are not valid:
#  - I2S carries up to 8 channels here, and is run at 48 kHz and 192 kHz
#  - TDM carries 8 or 16 channels, at up to 96 kHz
#  - XUD on the same tile as I2S only tests that the clock works, so it is run
#    for one configuration and not swept
PARAMS = Pyxsim.TestParams(Path(__file__).parent / "i2s_loopback_params.json")


def do_test(config, test_file, options, capfd):

    desc = config.name
    testname = Path(__file__).stem
    binary = Path(__file__).parent / testname / "bin" / desc / f"{testname}_{desc}.xe"

    tester = testers.ComparisonTester(open(Path(__file__).parent / "pass.expect"))

    loopback_args = (
        "-port tile[0] XS1_PORT_1M 1 0 -port tile[0] XS1_PORT_1I 1 0 "
        + "-port tile[0] XS1_PORT_1N 1 0 -port tile[0] XS1_PORT_1J 1 0 "
        + "-port tile[0] XS1_PORT_1O 1 0 -port tile[0] XS1_PORT_1K 1 0 "
        + "-port tile[0] XS1_PORT_1P 1 0 -port tile[0] XS1_PORT_1L 1 0 "
        + "-port tile[0] XS1_PORT_1A 1 0 -port tile[0] XS1_PORT_1F 1 0 "
    )
    if config["i2s_role"] == "slave":
        loopback_args += (
            "-port tile[0] XS1_PORT_1B 1 0 -port tile[0] XS1_PORT_1H 1 0 "  # bclk
        )
        loopback_args += (
            "-port tile[0] XS1_PORT_1C 1 0 -port tile[0] XS1_PORT_1G 1 0 "  # lrclk
        )

    max_cycles = 1500000  # enough to reach the 10 skip + 100 test in sim at 48kHz

    simargs = [
        "--max-cycles",
        str(max_cycles),
        "--plugin",
        "LoopbackPort.dll",
        loopback_args,
    ]

    result = Pyxsim.run_on_simulator(
        binary,
        cmake=True,
        tester=tester,
        simargs=simargs,
        capfd=capfd,
        instTracing=options.enabletracing,
        vcdTracing=options.enablevcdtracing,
    )

    return result


@pytest.mark.parametrize("config", PARAMS.configs("test_i2s_loopback"), ids=str)
def test_i2s_loopback(config, test_file, options, capfd):

    result = do_test(config, test_file, options, capfd)

    assert result
