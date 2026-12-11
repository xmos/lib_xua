
.. _sec_api_defines:

Configuration defines
=====================

An application using the USB audio framework needs to have defines set for configuration.
Defaults for these defines are found in ``xua_conf_default.h``.

These defines should be overridden in an optional header file  ``xua_conf.h`` file or in the application's ``CMakeLists.txt``
for the relevant build configuration.

This section documents configuration defines and their defaults where applicable.

Code location (tile)
--------------------

.. doxygendefine:: XUA_AUDIO_IO_TILE_NUM
.. doxygendefine:: XUA_XUD_TILE_NUM
.. doxygendefine:: XUA_MIDI_TILE_NUM
.. doxygendefine:: XUA_SPDIF_TX_TILE_NUM
.. doxygendefine:: XUA_MIC_PDM_TILE_NUM
.. doxygendefine:: XUA_PLL_REF_TILE_NUM

Channel counts
--------------

.. doxygendefine:: NUM_USB_CHAN_OUT
.. doxygendefine:: NUM_USB_CHAN_IN
.. doxygendefine:: I2S_CHANS_DAC
.. doxygendefine:: I2S_CHANS_ADC

Frequencies and clocks
----------------------

.. doxygendefine:: MAX_FREQ
.. doxygendefine:: MIN_FREQ
.. doxygendefine:: DEFAULT_FREQ
.. doxygendefine:: MCLK_441
.. doxygendefine:: MCLK_48
.. doxygendefine:: XUA_USE_SW_PLL
.. doxygendefine:: XUA_FB_USE_REF_CLOCK

See :ref:`xua_usb_synchronisation` for ``XUA_SYNCMODE`` and its available modes.

Audio Class
-----------

.. doxygendefine:: AUDIO_CLASS
.. doxygendefine:: XUA_AUDIO_CLASS_HS
.. doxygendefine:: XUA_AUDIO_CLASS_FS
.. doxygendefine:: XUA_USB_BUS_SPEED

Feature configuration
---------------------

I²S/TDM
^^^^^^^

.. doxygendefine:: CODEC_MASTER
.. doxygendefine:: XUA_I2S_N_BITS
.. doxygendefine:: XUA_PCM_FORMAT
.. doxygendefine:: I2S_CHANS_PER_FRAME
.. doxygendefine:: AUD_TO_USB_RATIO

MIDI
^^^^

.. doxygendefine:: MIDI
.. doxygendefine:: MIDI_RX_PORT_WIDTH

S/PDIF
^^^^^^

.. doxygendefine:: XUA_SPDIF_TX_EN
.. doxygendefine:: SPDIF_TX_INDEX
.. doxygendefine:: XUA_SPDIF_RX_EN
.. doxygendefine:: SPDIF_RX_INDEX

ADAT
^^^^

.. doxygendefine:: XUA_ADAT_RX_EN
.. doxygendefine:: XUA_ADAT_TX_EN

For channel assignments, see :numref:`opt_adat_rx_defines` and
:numref:`opt_adat_tx_defines`.

PDM microphones
^^^^^^^^^^^^^^^

.. doxygendefine:: XUA_NUM_PDM_MICS
.. doxygendefine:: XUA_PDM_MIC_USE_PDM_ISR
.. doxygendefine:: XUA_PDM_MIC_USE_DDR
.. doxygendefine:: XUA_PDM_MIC_INDEX

DFU
^^^

See the `lib_dfu documentation <https://www.xmos.com/libraries/lib_dfu>`_ for
additional options. Set options that ``lib_xua`` does not own in an
optional ``xua_conf_dfu.h`` or in the application's ``CMakeLists.txt``.
When migrating an explicit flash device specification from the earlier
``lib_xua`` DFU implementation, rename ``DFU_FLASH_DEVICE`` to
``DFU_USER_FLASH_DEVICE``.

``lib_xua`` sets ``DFU_ENABLE``, ``DFU_USB_EN``, ``DFU_BCD_DEVICE`` and
``DFU_QUAD_SPI_FLASH`` from ``XUA_DFU_EN``, ``XUA_USB_EN``, ``BCD_DEVICE``
and ``XUA_QUAD_SPI_FLASH``, respectively. It also sets the DFU clock block
and whether the DFU server runs as part of Endpoint 0.

.. doxygendefine:: XUA_DFU_EN

HID
^^^

.. doxygendefine:: HID_CONTROLS

USB device configuration
------------------------

.. doxygendefine:: VENDOR_STR
.. doxygendefine:: VENDOR_ID
.. doxygendefine:: PRODUCT_STR
.. doxygendefine:: PRODUCT_STR_A2
.. doxygendefine:: PRODUCT_STR_A1
.. doxygendefine:: SERIAL_STR
.. doxygendefine:: PID_AUDIO_1
.. doxygendefine:: PID_AUDIO_2
.. doxygendefine:: BCD_DEVICE


Stream Formats
--------------

Output/playback
^^^^^^^^^^^^^^^

.. doxygendefine:: OUTPUT_FORMAT_COUNT

.. doxygendefine:: STREAM_FORMAT_OUTPUT_1_RESOLUTION_BITS
.. doxygendefine:: STREAM_FORMAT_OUTPUT_2_RESOLUTION_BITS
.. doxygendefine:: STREAM_FORMAT_OUTPUT_3_RESOLUTION_BITS

.. doxygendefine:: HS_STREAM_FORMAT_OUTPUT_1_SUBSLOT_BYTES
.. doxygendefine:: HS_STREAM_FORMAT_OUTPUT_2_SUBSLOT_BYTES
.. doxygendefine:: HS_STREAM_FORMAT_OUTPUT_3_SUBSLOT_BYTES

.. doxygendefine:: FS_STREAM_FORMAT_OUTPUT_1_SUBSLOT_BYTES
.. doxygendefine:: FS_STREAM_FORMAT_OUTPUT_2_SUBSLOT_BYTES
.. doxygendefine:: FS_STREAM_FORMAT_OUTPUT_3_SUBSLOT_BYTES

.. doxygendefine:: STREAM_FORMAT_OUTPUT_1_DATAFORMAT
.. doxygendefine:: STREAM_FORMAT_OUTPUT_2_DATAFORMAT
.. doxygendefine:: STREAM_FORMAT_OUTPUT_3_DATAFORMAT

.. doxygendefine:: XUA_OUTPUT_AUDIO20_CHANNEL_MASK
.. doxygendefine:: XUA_OUTPUT_AUDIO10_CHANNEL_MASK

Input/recording
^^^^^^^^^^^^^^^

.. doxygendefine:: INPUT_FORMAT_COUNT

.. doxygendefine:: STREAM_FORMAT_INPUT_1_RESOLUTION_BITS

.. doxygendefine:: HS_STREAM_FORMAT_INPUT_1_SUBSLOT_BYTES

.. doxygendefine:: FS_STREAM_FORMAT_INPUT_1_SUBSLOT_BYTES

.. doxygendefine:: STREAM_FORMAT_INPUT_1_DATAFORMAT

Volume control
--------------

.. doxygendefine:: OUTPUT_VOLUME_CONTROL
.. doxygendefine:: INPUT_VOLUME_CONTROL
.. doxygendefine:: MIN_VOLUME
.. doxygendefine:: MAX_VOLUME
.. doxygendefine:: VOLUME_RES

Mixing
------

.. doxygendefine:: XUA_MIXER_EN
.. doxygendefine:: XUA_MAX_MIX_COUNT
.. doxygendefine:: XUA_MIX_INPUTS
.. doxygendefine:: XUA_MIN_MIXER_VOLUME
.. doxygendefine:: XUA_MAX_MIXER_VOLUME
.. doxygendefine:: XUA_VOLUME_RES_MIXER
.. doxygendefine:: XUA_OUT_VOLUME_IN_MIXER
.. doxygendefine:: XUA_OUT_VOLUME_AFTER_MIX
.. doxygendefine:: XUA_IN_VOLUME_IN_MIXER
.. doxygendefine:: XUA_IN_VOLUME_AFTER_MIX

Power
-----

.. doxygendefine:: XUA_POWERMODE
.. doxygendefine:: XUA_CHAN_BUFF_CTRL
.. doxygendefine:: XUA_BMAX_POWER
.. doxygendefine:: XUA_LOW_POWER_NON_STREAMING
