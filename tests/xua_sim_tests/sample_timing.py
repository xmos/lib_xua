# Copyright 2026 XMOS LIMITED.
# This Software is subject to the terms of the XMOS Public Licence: Version 1.
"""Timing checks for the stereo 192 kHz decouple fixtures on XK-EVK-XU316.

The exchange that this file measures
------------------------------------

AudioHub and decouple exchange words on one channel in each sample period.
Each channel operation has an endpoint name in the firmware. The internal
Timing Analysis tool (XTA) gives the address of each name::

    AudioHub (xua_audiohub_st.h)               decouple (decouple.xc)

    xua_audio_request   output, 1 word   --->  interrupt on the channel, then
                                               xua_decouple_request   input
    xua_audio_playback  input, 2 words   <---  the playback samples
    xua_audio_capture   output, 2 words  --->  the capture samples

A build with no playback channels sends one word back, not two samples.
AudioHub reads it at ``xua_audio_dummy``.

When a stream starts or stops, or the sample rate changes, decouple sends a
command and not samples. AudioHub then reads the command and the exchange
ends there::

    xua_audio_request   output, 1 word   --->
    xua_audio_command   input            <---  the command

Thus each request has one of two results: a sample transfer or a command.

What the trace gives
--------------------

The xsim processor trace has one record each time a thread issues an
instruction. ``processor_events()`` keeps the records at the named addresses
and gives one event for each: its name, tile, thread, time and ``paused``.
The time is in system cycles: 600 in a microsecond in these fixtures.

An instruction that cannot complete is paused, for example an output to a
channel that is not ready. The thread issues the same instruction again
later. The trace then has two or more events for one operation: the paused
attempts, then the attempt that completes.

What the check measures
-----------------------

1. Response times. Each starts at the first attempt of AudioHub to send the
   request, thus it includes the time that AudioHub waits to send. Each ends
   at one of the later operations of the same exchange.
2. The interrupt of decouple for each sample: how long it waits, how long it
   runs, and how long the code that it interrupts cannot run.

See ``sample_timing.rst`` for the results on ``develop`` and for the limits.
"""

from Pyxta import endpoints
from Pyxsim.timing import responses, timestamps
from Pyxsim.trace import interrupts, processor_events


def check_sample_timing(binary, trace, *, playback, capture, commands):
    """Check whole transfers, including the command exchanges during restart.

    ``binary`` is the executable and ``trace`` is the processor trace of its
    run in xsim. ``playback`` and ``capture`` tell if the fixture has those
    channels. ``commands`` is the number of commands that decouple sends in
    this simulation.
    """
    # The endpoint names of the exchange. See the diagram at the top of the file.
    request = "xua_audio_request"
    command = "xua_audio_command"
    decouple = "xua_decouple_request"
    reply = "xua_audio_playback" if playback else "xua_audio_dummy"
    record = "xua_audio_capture"

    # The operations that must follow each request of a sample transfer, in
    # order. The fixtures are stereo: two playback words and two capture words.
    frame = [decouple] + [reply] * (2 if playback else 1)
    if capture:
        frame += [record, record]

    # The first instruction of the interrupt handler of decouple. It is not a
    # channel operation. The check uses its address to identify the interrupt.
    entry = "handle_audio_request_entry"

    # Ask XTA for the address of each name: locations is {(tile, pc): name}.
    # XTA can take 45 s to list the endpoints on a computer that has other work.
    locations = endpoints(binary, entry, request, command, *frame, timeout=300)

    # Keep the address of the handler as vector and remove it from the names
    # to find in the trace. The names that stay are all channel operations.
    vector, = [key for key, name in locations.items() if name == entry]
    del locations[vector]

    # One event for each attempt at each named operation, in time order.
    with trace.open("rb") as stream:
        events = list(processor_events(stream, locations))

    # ---- Part 1: find what followed each request ----

    # attempts: for each request, the time of the first attempt of AudioHub
    # to send it. All response times start here.
    # Include any wait to send the request in the response time. Interrupt
    # latency starts only when the request has reached the channel.
    attempts = timestamps(events, request, first_attempt=True)

    # completed: the events of the attempts that completed. The paused
    # attempts are not in this list, thus each operation is in it one time.
    # starts: the position of each request in completed.
    # A request either takes a command or reaches the sample ISR. Validate
    # each sequence before pairing so a missed sample cannot shift the rest.
    completed = [e for e in events if not e.paused]
    starts = [i for i, e in enumerate(completed) if e.name == request]
    assert starts[0] == 0  # The first operation of the trace must be a request.

    # Put each request into one of two lists. Each list has the time of the
    # first attempt to send the request.
    samples = []   # Requests that had a sample transfer.
    sent = []      # For the same requests: the time that the request completed.
    controls = []  # Requests that had a command.
    # For each request: attempt is its first attempt, i is its position in
    # completed, and end is the position of the next request. The operations
    # between i and end are thus the operations that this request caused.
    for attempt, i, end in zip(attempts, starts, starts[1:] + [len(completed)], strict=True):
        sequence = [e.name for e in completed[i + 1:end]]
        if sequence == [command]:
            controls.append(attempt)
        else:
            # All the words of the sample transfer, in the correct order, and no others.
            assert sequence == frame, f"Unexpected transfer at cycle {completed[i].tick}: {sequence}"
            samples.append(attempt)
            sent.append(completed[i].tick)

    assert len(controls) == commands, f"Expected {commands} control transfers, got {len(controls)}"
    # 192 kHz has 24 samples in a high-speed microframe.
    assert len(samples) >= 24, "Expected at least one nominal HS packet"

    # ---- Part 2: the response time to each request ----

    # inputs: for each sample transfer, the time that the interrupt handler of
    # decouple read the request.
    inputs = timestamps(events, decouple)

    # responses(a, b) pairs the times in a with the times in b, in order, and
    # gives b - a for each pair. With per_request=2 there are two times in b
    # for each time in a, and the result ends at the second one. Thus each
    # result below is the time from the first attempt to send the request to:
    #   "ISR input":      decouple reads the request in its interrupt handler.
    #   "playback":       AudioHub reads the second playback sample.
    #   "dummy reply":    AudioHub reads the one word of a build with no playback.
    #   "capture output": AudioHub sends the second capture sample.
    #   "command":        AudioHub reads the command.
    measurements = {
        "ISR input": responses(samples, inputs),
        "playback" if playback else "dummy reply":
            responses(samples, timestamps(events, reply), per_request=2 if playback else 1),
    }
    if capture:
        measurements["capture output"] = responses(samples, timestamps(events, record), per_request=2)
    if controls:
        measurements["command"] = responses(controls, timestamps(events, command))

    # 600 MHz, one frame = 3125 cycles. The tighter regression limit is for
    # these four-thread simulated workloads, not a bound on a complete system.
    for name, cycles in measurements.items():
        print(f"AudioHub request to {name}: {len(cycles)} transfers, max {max(cycles)} cycles")
        assert max(cycles) <= 600, f"{name} took {max(cycles)} cycles (limit 1 us)"

    # ---- Part 3: the interrupt of decouple for each sample ----

    # owner: the first completed read of the request in decouple. It gives
    # the tile and the thread that take the interrupt.
    owner = next(e for e in completed if e.name == decouple)

    # services: one record for each interrupt on that thread, in time order.
    #   vector:  the address of the handler.
    #   start:   the time that the thread took the interrupt.
    #   end:     the time that the interrupted code issued its next
    #            instruction, or the time of the next interrupt if that
    #            came first.
    #   resumed: True if the interrupted code issued an instruction before
    #            the next interrupt. False if the next interrupt came first.
    # The next request can arrive during the previous ISR. In this case
    # foreground execution may not resume between interrupts.
    with trace.open("rb") as stream:
        services = list(interrupts(stream, tile=owner.tile, thread=owner.thread))
    # One interrupt for each sample transfer, and no other interrupts on this thread.
    assert len(services) == len(samples)

    # bursts: each time that the interrupted (foreground) code could not run.
    # That is one interrupt, or two or more interrupts with no foreground
    # instruction between them. burst_start is the start of the first
    # interrupt of the burst in progress, or None between bursts.
    bursts = []
    burst_start = None
    # For sample i: start is the time that the request completed, received is
    # the time that the handler read it, and irq is its interrupt.
    for i, (start, received, irq) in enumerate(zip(sent, inputs, services, strict=True)):
        # The interrupt must be the handler of the audio request.
        assert (owner.tile, irq.vector) == vector
        # The order of one sample: the request completes, the thread takes
        # the interrupt, the handler reads the request, the handler ends.
        assert start <= irq.start <= received < irq.end, f"Sample {i} at cycle {start}: {irq}"
        if burst_start is None:
            burst_start = irq.start
        if irq.resumed:
            # The foreground code runs again: the burst ends here.
            bursts.append(irq.end - burst_start)
            burst_start = None

    # latency: the longest time from a completed request to its interrupt.
    # duration: the longest time of one interrupt.
    latency = max(irq.start - start for start, irq in zip(sent, services, strict=True))
    duration = max(irq.end - irq.start for irq in services)
    print(f"Max interrupt latency {latency}, service {duration}, foreground delay {max(bursts)} cycles; "
          f"{len(services) - len(bursts)} back-to-back interrupts")
    # 3125 cycles is one sample period at 192 kHz. If the foreground code
    # cannot run for that long, it cannot do its work for each sample.
    assert max(bursts) < 3125, "Decouple foreground could not run for a full 192 kHz frame"
