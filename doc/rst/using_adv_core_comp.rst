|newpage|

Running the core components
===========================

The following excerpts show how to connect the core components for a
bidirectional audio device with explicit feedback. Function arguments
and endpoint counts depend on the enabled features. See
:ref:`sec_api_component` and the library's ``main.xc`` for the full
configuration-dependent wiring::

    par
    {
        /* Endpoint 0 thread from lib_xua */
        XUA_Endpoint0(c_ep_out[0], c_ep_in[0], c_aud_ctl, ...);

        /* Buffering threads - handles audio data to/from EP's and gives/gets data to/from the audio I/O thread */
        /* Note, this spawns two threads */
        XUA_Buffer(c_ep_out[ENDPOINT_NUMBER_OUT_AUDIO], c_ep_in[ENDPOINT_NUMBER_IN_AUDIO],
                   c_ep_in[ENDPOINT_NUMBER_IN_FEEDBACK], c_sof, c_aud_ctl, p_for_mclk_count, c_aud);

        /* AudioHub/IO thread does most of the audio IO i.e. I2S (also serves as a hub for all audio) */
        XUA_AudioHub(c_aud, ...) ;
    }

``XUA_Buffer()`` expects the ``p_for_mclk_count`` argument to be clocked from the audio master clock
before receiving it as a parameter. The following code satisfies this requirement::

    {
        /* Connect master-clock clock-block to clock-block pin */

        /* Clock clock-block from mclk pin */
        set_clock_src(clk_audio_mclk_usb, p_mclk_in_usb);

        /* Clock the "count" port from the clock block */
        set_port_clock(p_for_mclk_count, clk_audio_mclk_usb);

        /* Set the clock off running */
        start_clock(clk_audio_mclk_usb);

        XUA_Buffer(c_ep_out[ENDPOINT_NUMBER_OUT_AUDIO], c_ep_in[ENDPOINT_NUMBER_IN_AUDIO],
                   c_ep_in[ENDPOINT_NUMBER_IN_FEEDBACK], c_sof, c_aud_ctl, p_for_mclk_count, c_aud);
    }

.. note:: Keeping this configuration outside of ``XUA_Buffer()`` means the possibility of sharing the
   ``p_mclk_in_usb`` port with additional tasks is not precluded.

For USB connectivity, run ``XUD_Main()`` (from
`lib_xud <https://www.xmos.com/libraries/lib_xud>`_) on the USB tile::

    /* Low level USB device layer thread */
    on tile[XUA_XUD_TILE_NUM]: XUD_Main(c_ep_out, XUA_ENDPOINT_COUNT_OUT,
        c_ep_in, XUA_ENDPOINT_COUNT_IN, c_sof, epTypeTableOut, epTypeTableIn,
        XUD_SPEED_HS, XUD_PWR_SELF);

Additionally, the required communication channels must also be declared::

    /* Channel arrays for lib_xud */
    chan c_ep_out[XUA_ENDPOINT_COUNT_OUT];
    chan c_ep_in[XUA_ENDPOINT_COUNT_IN];

    /* Channel for communicating SOF notifications from XUD to the Buffering threads */
    chan c_sof;

    /* Channel for audio data between buffering threads and AudioHub/IO thread */
    chan c_aud;

    /* Channel for communicating control messages from EP0 to the rest of the device (via the buffering threads) */
    chan c_aud_ctl;

For a complete application, also configure the endpoint type tables, the
USB power mode and any VBUS sensing required by the board, and instantiate
the tasks and ports for your physical audio interfaces.

