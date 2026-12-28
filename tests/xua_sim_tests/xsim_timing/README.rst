xsim endpoint timing
====================

Use ``#pragma xta endpoint`` on channel or port operations. Build with debug
information and use the **same executable** for XTA and xsim. The Python
reader needs only the standard library. Run this example from the directory
containing ``xsim_timing`` with the XTC Tools environment active::

    xcc -O3 -g -target=XK-EVK-XU316 xsim_timing/examples/ping.xc -o ping.xe
    xsim --max-cycles 200000 --trace-to ping.trace ping.xe

.. code-block:: python

    from statistics import mean
    from xsim_timing import endpoints, processor_events, responses, timestamps

    locations = endpoints("ping.xe", "request", "reply")
    with open("ping.trace", "rb") as trace:
        events = list(processor_events(trace, locations))

    requests = timestamps(events, "request")
    replies = timestamps(events, "reply")
    cycles = responses(requests, replies)
    assert len(cycles) == 3
    assert max(cycles) < 1500
    print(min(cycles), mean(cycles), max(cycles))

``xta --console-basic -load ping.xe -list endpoints -exit`` shows the
mapping. An annotation can have several addresses after inlining or loop
unrolling. The reader accepts these copies, ignores unavailable copies and
rejects missing names, distinct source sites with the same name and selected
names sharing an address. A PC is local to its tile.

Measurement semantics
---------------------

* ``processor_events`` streams the XTC 15.3.1 processor trace in binary
  mode. It selects records by tile and PC, including either instruction
  of a dual-issued pair. It does not inspect instruction names or operands.
  Use ``--disable-symbols`` to reduce file size.
* A paused operation (``P``) can be issued again. ``timestamps`` returns
  the successful retry, or the original issue with ``first_attempt=True``.
  A completed output need not mean the peer has read the data. Measure the
  receiving endpoint to establish that. Use a complete trace: the reader
  cannot infer an earlier attempt before tracing started.
* Use ``tile=`` and ``thread=`` to select one producer when threads share
  code. ``start=`` is inclusive and ``stop=`` exclusive, based on completion
  ticks. Without a stop, an unmatched pause at the end raises an error.
* ``periods(ticks)`` returns successive intervals. ``responses`` requires
  one outstanding request at a time. With ``per_request=2`` it checks for
  two ordered replies before the next request and times the second one.
  Both functions return all intervals for distribution and deadline checks.
  Check the event count separately: a trace can end between transactions.
* Use a common simulation time base. In the example, the processor trace
  uses 600 MHz system cycles on both tiles (600 ticks per microsecond).
  These are observed intervals for this run, not worst-case bounds.

VCD observations
----------------

With ``--vcd-tracing "-o ping.vcd -tile tile[0] -instructions -tile tile[1]
-instructions"``, pass the binary file and the same mapping to
``vcd_observations``. Its timestamps are in picoseconds using the VCD
timescale. A PC signal reports changes only. A retry at the same address
can be invisible. A dual-issued pair can also have only one visible PC.
Consequently these events have ``paused=None`` and ``timestamps`` rejects
them. Use them to correlate observations with waveforms, not for completion
deadlines.
