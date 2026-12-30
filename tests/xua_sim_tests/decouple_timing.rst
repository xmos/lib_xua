Decouple computation at 192 kHz
===============================

``test_decouple_timing.py`` uses the internal Timing Analysis tool (XTA)
to check the computation time of the sample interrupt. If ``xta`` is not
on the path, pytest skips the test and shows the reason. From the
configured simulation test directory, run::

    python -m pytest -rs test_decouple_timing.py

The test builds the ``timing`` configuration of three stereo decouple
fixtures. This configuration has the compiler options of the 192 kHz
functional test and a constant seed. It has its own executable, thus
the timing test and the functional test do not build one target at the
same time.

Each fixture has a standalone ``timing.xta``. For example, from
``test_decouple_in_underflow`` after the build, run::

    xta --console-basic -load bin/timing/test_decouple_in_underflow_timing.xe \
        -source timing.xta -print summary -list unknowns '*' -exit

Limits
------

Each limit is a regression limit. It is the time of the baseline plus 5%,
rounded down to 1 ns. It is not a deadline of the hardware. One
instruction is 8.3 ns, thus a change in instruction position does not
cause a failure, but one more channel does.

The baseline is ``develop`` at ``3b52818b`` with the names that this test
adds, XTC Tools 15.3.1, XTA 23-15c56bc94, ``-O3``, XK-EVK-XU316, four
tasks on tile 0 at 600 MHz. The table gives times in ns.

================  ========  =========  ============  ============
Fixture           ISR       ISR limit  GetADCCounts  Counts limit
================  ========  =========  ============  ============
OUT underflow       2733.3       2870         583.3           612
IN underflow        2158.3       2266         583.3           612
OUT overflow        1241.7       1303             —             —
================  ========  =========  ============  ============

To change a limit, measure the new baseline, and write its commit and
the tool versions here.

Routes
------

The ISR route starts at ``handle_audio_request_entry`` in single-issue
mode. It includes the register saves, the call to ``handle_audio_request``
and the register restores. It stops at ``handle_audio_request_restored``,
before ``krestsp`` and ``kret``. XTA cannot resolve the interrupted PC.
The route excludes printing after a failed assertion. Assertions remain
active in xsim.

Each channel loop can run at most twice. XTA can combine the maximum
number of active channels with the maximum number of unused channels,
so the result can be conservative. The tests supply bounds by source
label because channel-count macros can contain expressions that
``#pragma xta loop`` cannot parse.

``GetADCCounts`` runs outside the ISR. These limits check computation
only. XTA does not add the time for interrupt service to a foreground
route or bound the delay before interrupt entry.

Unknown times
-------------

XTA does not know how long a channel operation waits, and it gives each
one an unknown time. AudioHub is the other end of each channel operation
in the interrupt. Each of these operations has an endpoint name in
``decouple.xc``. The test gives these names to ``Pyxta.check``, which
permits an unknown time only at these endpoints. An unknown time at a
different instruction, for example a port input, fails the test.
