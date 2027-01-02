# Copyright 2022-2027 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
import pytest
import time
import Pyxsim
from pathlib import Path
import subprocess

@pytest.fixture()
def test_file(request):
    return str(request.node.fspath)


# A PR run must be the same for each PR, thus the smoke level has a constant
# seed. The other levels take the seed from the clock, one time for the run.
SMOKE_SEED = 1
LEVELS = ["smoke", "default", "extended"]


def pytest_configure(config):
    if hasattr(config, "workerinput"):  # A pytest-xdist worker uses the seed of the controller
        config.test_seed = config.workerinput["test_seed"]
        return
    seed = config.getoption("seed")
    if seed is None:
        seed = SMOKE_SEED if config.getoption("level") == "smoke" else int(time.time())
    config.test_seed = seed


@pytest.hookimpl(optionalhook=True)
def pytest_configure_node(node):
    node.workerinput["test_seed"] = node.config.test_seed


def pytest_report_header(config):
    return f"test level: {config.getoption('level')}, seed: {config.test_seed}"


@pytest.fixture(scope="session")  # Use same seed for whole run
def test_seed(request):
    return str(request.config.test_seed)


def pytest_addoption(parser):
    parser.addoption(
        "--level",
        default="smoke",
        choices=LEVELS,
        help="Test coverage level. smoke: fixed stimuli for PR runs. default and extended: random stimuli are permitted",
    )

    parser.addoption(
        "--seed",
        type=int,
        default=None,
        help="Seed for random stimuli. Use it to repeat a run of the default or extended level",
    )

    parser.addoption(
        "--enabletracing",
        action="store_true",
        default=False,
        help="Run tests with instruction tracing",
    )

    parser.addoption(
        "--enablevcdtracing",
        action="store_true",
        default=False,
        help="Run tests with vcd tracing",
    )


@pytest.fixture
def options(request):
    yield request.config.option
