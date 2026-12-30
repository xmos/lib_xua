USB audio endpoint computation
==============================

This test requires the internal Timing Analysis tool (XTA).
If ``xta`` is not on the path, pytest skips the test.

Run ``python -m pytest -s test_endpoint_timing.py`` from the configured
simulation test directory. This test links the library main, XUD, stereo
playback and recording, and explicit feedback. No device or simulator
input is necessary.

Each limit is a regression limit. It is the time of the baseline plus 5%,
rounded down to 1 ns. It is not a deadline of the hardware. One
instruction is 8.3 ns.

The baseline is ``develop`` at ``3b52818b`` with the labels that this test
adds, XTC Tools 15.3.1, XTA 23-15c56bc94, four tasks, 600 MHz and ``-O3``.
The table gives XTA computation in ns on tile 0. To change a limit,
measure the new baseline, and write its commit and the tool versions here
and in ``BASELINE`` in the test.

================  =======  ==========  =========  =========
Handler              MCLK  MCLK limit  Reference  Ref limit
================  =======  ==========  =========  =========
Control            1208.3        1268     1241.7       1303
USB IN              308.3         323      308.3        323
Feedback            658.3         691      641.7        673
USB OUT             500.0         525      508.3        533
SOF, all paths     1141.7        1198     1708.3       1793
SOF, no update      433.3         454      991.7       1041
================  =======  ==========  =========  =========

The first XTA pass locates the select wait and the two XUD stall loops.
Its loop total is unsuitable for timing individual events. The second
pass times every location of each case label up to the select wait,
including event setup for the next iteration. The ordinary SOF route
excludes the update after 128 SOFs. The all-path route includes it.

The test writes the second pass to a ``.xta`` script beside the executable.
The addresses apply only to that build. For example, from ``bin/ref`` run::

    xta --console-basic -load test_endpoint_timing_ref.xe \
        -source test_endpoint_timing_ref.xta -print summary -list unknowns '*' -exit

``Pyxta.check`` also verifies the number and type of unknown instructions.
The channel operations of these routes are in ``lib_xud``, which has no
endpoint names for them. The test thus permits their unknown times by
instruction name.

The isochronous endpoints are not halted, so the XUD stall checks each
run once. XTA does not know how long a channel operation waits. The
limits apply to computation, not to USB scheduling or buffer readiness.
The IN and OUT routes end in the endpoint task. The separate decouple
task rearms the audio buffers.
