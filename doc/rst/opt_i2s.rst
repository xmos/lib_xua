|newpage|

I²S/TDM
=======

I²S/TDM is typically fundamental to most products and is built into the ``XUA_AudioHub()`` thread.

:numref:`opt_i2s_defines` lists the defines that affect the I²S implementation.

|beginfullwidth|

.. _opt_i2s_defines:

.. list-table:: I²S defines
   :header-rows: 1
   :widths: 20 40 20

   * - Define
     - Description
     - Default
   * - ``I2S_CHANS_DAC``
     - The desired number of output channels via I2S (0 for disabled)
     - N/A (Must be defined)
   * - ``I2S_CHANS_ADC``
     - The desired number of input channels via I2S (0 for disabled)
     - N/A (Must be defined)
   * - ``XUA_PCM_FORMAT``
     - Enables either TDM or I2S mode
     - ``XUA_PCM_FORMAT_I2S``
   * - ``I2S_CHANS_PER_FRAME``
     - Number of channels per serial audio frame on each data line
     - ``2`` for I²S, ``8`` for TDM
   * - ``CODEC_MASTER``
     - Sets if `xcore` is I2S master or slave
     - ``0`` (`xcore` is master)
   * - ``XUA_I2S_N_BITS``
     - I2S/TDM word length (16, 32-bit supported)
     - ``32``
   * - ``AUD_TO_USB_RATIO``
     - Ratio of the I²S/TDM frame rate to the USB Audio sample rate (``1`` or ``3``)
     - ``1``
   * - ``I2S_DOWNSAMPLE_MONO_IN``
     - Set to ``1`` to downsample only the left input channel on each I²S data line
     - ``0`` (downsample all input channels when conversion is enabled)

|endfullwidth|

Sample rate conversion
----------------------

Set ``AUD_TO_USB_RATIO`` to ``3`` to run the serial audio interface at three times the USB Audio sample rate.
AudioHub upsamples each playback channel before sending samples to the DAC and downsamples captured audio
for USB. Add ``lib_src`` to the application's ``APP_DEPENDENT_MODULES`` to enable this configuration.
The default value of ``1`` uses the same rate on both sides and disables conversion.

``MIN_FREQ``, ``MAX_FREQ`` and ``DEFAULT_FREQ`` still specify USB Audio sample rates. For example, a USB
Audio stream at 16 kHz uses a 48 kHz serial audio frame rate with ``AUD_TO_USB_RATIO`` set to ``3``.
Choose ``MCLK_441`` and ``MCLK_48`` to suit the resulting serial audio frame rates and bit-clock requirements.

With ``AUD_TO_USB_RATIO`` set to ``3``, setting ``I2S_DOWNSAMPLE_MONO_IN`` to ``1`` applies the down-sampling
filter only to the left channel on each I²S ADC data line. The right channel still supplies one sample per
USB Audio sample period, without down-sampling filtering. The configured USB Audio channel count does not
change. Mono input down-sampling is unavailable with ``XUA_PCM_FORMAT_TDM``.

The library derives ``I2S_DOWNSAMPLE_CHANS_IN`` from ``I2S_CHANS_ADC``: it is half the input channel count
in mono mode and the full count otherwise.

Ports
-----

The I²S code expects that the ports required for I²S (master clock, LR-clock, bit-clock and data lines) are defined in the application XN file on the relevant ``Tile``.
For example::

    <Tile Number="0" Reference="tile[0]">
        <Port Location="XS1_PORT_1A"  Name="PORT_MCLK_IN"/>
        <Port Location="XS1_PORT_1B"  Name="PORT_I2S_LRCLK"/>
        <Port Location="XS1_PORT_1C"  Name="PORT_I2S_BCLK"/>
        <Port Location="XS1_PORT_1D"  Name="PORT_I2S_DAC0"/>
        <Port Location="XS1_PORT_1E"  Name="PORT_I2S_DAC1"/>
        <Port Location="XS1_PORT_1F"  Name="PORT_I2S_ADC0"/>
        <Port Location="XS1_PORT_1G"  Name="PORT_I2S_ADC1"/>
    </Tile>

All of the I²S/TDM related ports must be 1-bit ports.

.. note::

    TDM mode allows 8 channels (rather than 2) to be supplied on each data-line.

.. note::

    Data output/input is in "I²S" format, rather than, say "left-justified" or "right-justified" formats.
    I²S format specifies a single bit-clock delay after the LR-clock transition before sample-data is driven/received.
    This also applies to TDM mode. TDM support in ADC/DAC hardware is quite varied, an "offset" value may need to be programmed into
    the external device for compatible operation.
