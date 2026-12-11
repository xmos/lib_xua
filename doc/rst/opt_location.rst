|newpage|

Code Location
=============

When designing a system there is a choice as to which hardware resources to use for each interface.
In a multi-tile system the codebase needs to be informed as to which tiles to use for these hardware
resources and associated code.

A series of defines are used to allow the programmer to easily move code between tiles. Arguably the
most important of these are ``XUA_AUDIO_IO_TILE_NUM`` and ``XUA_XUD_TILE_NUM``.
:numref:`opt_location_defines` shows a full listing of these ``TILE`` defines.

.. note::

    The tools generate a tile number define for each named port in the
    application's XN file. For a port named ``PORT_I2S_DAC0``, they generate
    ``PORT_I2S_DAC0_TILE_NUM``. The library uses these port defines to infer
    tile settings where supported. Prefer placing ports in the XN file
    and using the inferred settings where possible; check the defaults below
    when moving an interface to another tile.

.. tabularcolumns:: lp{5cm}l
.. _opt_location_defines:
.. list-table:: Tile defines
   :header-rows: 1
   :widths: 20 80 20

   * - Define
     - Description
     - Default
   * - ``XUA_AUDIO_IO_TILE_NUM``
     - Tile for I²S/TDM, ADAT transmit and the mixer
     - Tile of ``PORT_I2S_DAC0``, ``PORT_I2S_ADC0`` or ``PORT_I2S_BCLK``, in that order; otherwise ``0``
   * - ``XUA_XUD_TILE_NUM``
     - Tile for USB and its endpoint buffers, S/PDIF receive and ADAT receive
     - ``0``
   * - ``XUA_MIDI_TILE_NUM``
     - Tile on which MIDI resides
     - ``PORT_MIDI_IN_TILE`` or ``PORT_MIDI_OUT_TILE`` if defined, otherwise ``XUA_AUDIO_IO_TILE_NUM``
   * - ``XUA_SPDIF_TX_TILE_NUM``
     - Tile on which S/PDIF Tx resides
     - ``PORT_SPDIF_TX_TILE`` if defined, otherwise ``XUA_AUDIO_IO_TILE_NUM``
   * - ``XUA_MIC_PDM_TILE_NUM``
     - Tile on which PDM microphones resides
     - Tile of ``PORT_PDM_CLK`` if defined, otherwise ``XUA_AUDIO_IO_TILE_NUM``
   * - ``XUA_PLL_REF_TILE_NUM``
     - Tile on which reference signal to CS2100 resides
     - Tile of ``PORT_PLL_REF`` if defined, otherwise ``XUA_AUDIO_IO_TILE_NUM``

.. note::

    It should be ensured that the relevant port defines in the application XN file match the code
    location defines
