
.. _sec_api_defines:

Configuration defines
=====================

An application using the USB audio framework needs to have defines set for configuration.
Defaults for these defines are found in ``xua_conf_default.h``.

These defines should be overridden in an optional header file  ``xua_conf.h`` file or in the application's ``CMakeLists.txt``
for the relevant build configuration.

This section fully documents all of the settable defines and their default values (where appropriate).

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

Audio Class
-----------

.. doxygendefine:: AUDIO_CLASS
.. doxygendefine:: XUA_AUDIO_CLASS_HS
.. doxygendefine:: XUA_AUDIO_CLASS_FS


Feature configuration
---------------------

I²S/TDM
^^^^^^^

.. doxygendefine:: CODEC_MASTER
.. doxygendefine:: XUA_I2S_N_BITS
.. doxygendefine:: XUA_PCM_FORMAT
.. doxygendefine:: I2S_CHANS_PER_FRAME
.. doxygendefine:: AUD_TO_USB_RATIO
.. doxygendefine:: I2S_DOWNSAMPLE_MONO_IN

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
.. doxygendefine:: ADAT_RX_INDEX

PDM microphones
^^^^^^^^^^^^^^^

.. doxygendefine:: XUA_NUM_PDM_MICS
.. doxygendefine:: XUA_PDM_MIC_USE_PDM_ISR
.. doxygendefine:: XUA_PDM_MIC_USE_DDR
.. doxygendefine:: XUA_PDM_MIC_INDEX

DFU
^^^

Please see ``lib_dfu`` documentation for additional configuration options,
these defines can be overridden in an optional header file ``xua_conf_dfu.h``
file or in the application's ``CMakeLists.txt`` for the relevant build configuration.

What was ``DFU_FLASH_DEVICE`` has moved to ``lib_dfu``, now called ``DFU_USER_FLASH_DEVICE``.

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
