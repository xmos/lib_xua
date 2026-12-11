S/PDIF receive
==============

`xcore` devices can support S/PDIF receive up to 192 kHz - see `lib_spdif <https://www.xmos.com/libraries/lib_spdif>`__
for full specifications.

The S/PDIF receiver module uses a clock-block and a buffered one-bit port.
The clock-block is divided off a 100 MHz reference clock. The one bit port is buffered to 32 bits.
The receiver code uses this clock to over sample the input data.

The receiver outputs audio samples over a *streaming channel end* where data can be input using the
built-in input operator. ``lib_spdif`` also provides API functions that wrap up this communication.

The S/PDIF receive function never returns. The 32-bit value from the channel input comprises of
fields shown in :numref:`spdif_rx_word_structure`.

.. _spdif_rx_word_structure:

.. list-table:: S/PDIF receive word structure
     :header-rows: 1
     :widths: 10 32

     * - Bits
       -
     * - 0:3
       - A tag (see below)
     * - 4:28
       - PCM encoded sample value
     * - 29:31
       - User bits (parity, etc)

The tag has one of three values, as shown in :numref:`spdif_rx_tag`.

.. _spdif_rx_tag:

.. list-table:: S/PDIF receive tags
     :header-rows: 1
     :widths: 10 32

     * - Tag
       - Meaning
     * - FRAME\_X
       - Sample on channel 0 (Left for stereo)
     * - FRAME\_Y
       - Sample on another channel (Right if for stereo)
     * - FRAME\_Z
       - Sample on channel 0 (Left), and the first sample of a frame; can be used if the user bits need to be reconstructed.

See S/PDIF, IEC 60958-3:2006, specification for further details on format, user bits etc.

Usage and integration
---------------------

Since S/PDIF is a digital stream, the device's master clock must be synchronised to it. This is typically
done with an external device or the `xcore.ai` secondary PLL.
See :ref:`usb_audio_sec_clock_recovery`.

.. note::

   Due to the requirement for this clock recovery S/PDIF receive can only be used in Asynchronous
   mode.

The S/PDIF receive function communicates with the Clock Gen thread, which in turn passes audio data to the
Audio Hub thread. The Clock Gen thread also handles locking to the S/PDIF clock source. Again, see
:ref:`usb_audio_sec_clock_recovery`.

The Clock Gen thread discards words with bad parity. It saves the left
sample on a frame X or Z tag and queues the stereo pair on a frame Y tag
when the stream is valid and the FIFO is not in overflow. The Audio Hub
thread reads samples from this FIFO.

.. literalinclude:: ../../lib_xua/src/core/clocking/clockgen.xc
   :start-at: /* Check parity and ignore if bad */
   :end-before: spdifCounters.samples += 1;
   :dedent: 16
   :language: c

