Traditional sample transfer timing
==================================

``test_decouple_timing.py`` uses the internal Timing Analysis tool (XTA)
to find the channel transfers in the ``timing`` configuration of three
decouple fixtures. If ``xta`` is not on the path, pytest skips the test
and shows the reason. Run from the configured simulation test directory
with the XTC Tools and Python environment active::

    python -m pytest -rA test_decouple_timing.py

After the static check in ``decouple_timing.rst``, the test runs the same
executable in xsim with the data checks of the functional test. It reads
the XTA endpoints from the executable and measures the processor trace
of that run. The executable has a constant seed, thus the measured times
are the same in each run.

The simulated AudioHub uses the library's sample transfer code. Each
successful ``xua_audio_request`` must lead to one of two sequences:

* ``xua_audio_command`` for a stream or rate change.
* ``xua_decouple_request`` in the sample ISR, then two
  ``xua_audio_playback`` inputs (one ``xua_audio_dummy`` input for
  capture only), then two ``xua_audio_capture`` outputs if recording.

The reader counts a paused instruction on its successful retry only. The
playback measurement ends when the AudioHub receives the second word.
The capture measurement ends when the AudioHub sends the second word.
It does not include subsequent FIFO work in decouple.

Observed maxima in system cycles
--------------------------------

``develop`` at ``3b52818b``, XTC Tools 15.3.1, XTA 23-15c56bc94,
XK-EVK-XU316, four tasks on tile 0, 600 MHz, ``-O3``, seed 1. These
intervals start at the first attempt to send the AudioHub request. They
include any wait to send it.

=================  =========  ==============  ==============  =======
Fixture            ISR input  Playback input  Capture output  Command
=================  =========  ==============  ==============  =======
OUT underflow            368             416             476      274
IN underflow              94     122 (dummy)             177       36
OUT overflow              94             252               —        —
=================  =========  ==============  ==============  =======

The regression limit for each response is 600 cycles (1 µs). A 192 kHz
frame is 3125 cycles. These tests exercise decouple with simulated peers.
They do not measure pin timing, USB latency or worst-case contention in
a complete application.

Interrupts and foreground execution
-----------------------------------

The test pairs each sample request with one interrupt on the thread that
reads ``xua_decouple_request``. It checks the vector against the linked
``handle_audio_request_entry`` endpoint. The ISR must read the request
before it returns.

=================  ==========  =======  =======  ==========  ===========
Fixture            Interrupts  Latency  Service  Foreground  Re-entries
=================  ==========  =======  =======  ==========  ===========
OUT underflow             183      278      941        1227            7
IN underflow              320        4      731         731            0
OUT overflow              577        4      515         515            0
=================  ==========  =======  =======  ==========  ===========

Latency is the time from the completed request to the interrupt record. Service
starts at that record. It ends when the thread first issues the saved
instruction or takes another interrupt with the same saved PC. Foreground
delay includes all such consecutive interrupts until the saved instruction
issues, even if it pauses. The test requires this delay to be less than
one 192 kHz frame. The three time columns give maxima in system cycles.

Static timing
-------------

See ``decouple_timing.rst`` for the ISR computation check. XTA cannot
include the effect of interrupts on the foreground code.

To inspect the AudioHub computation up to the first playback input in
the OUT underflow fixture, set ``XE`` to the test executable and run::

    xta --console-basic -load "$XE" -config scale false \
        -config tasks 'tile[0]' 4 -add exclusion xua_audio_command \
        -analyze endpoints xua_audio_request xua_audio_playback \
        -set required - 5208 ns -print summary -exit

A command replaces the sample transfer. Exclude it here to avoid following
the test harness to a later request. XTA reports 25 ns with two unknowns
for this path. The channel waits are unknown to XTA. Use the trace to
measure the elapsed response. This route does not time the ISR.
