|newpage|

.. _sec_advanced_usage:

**************
Advanced usage
**************

Whilst it is possible to program USB Audio devices using ``lib_xua`` by only setting defines
(see :ref:`sec_basic_usage_codeless`) some developers may want to code a USB Audio device from
scratch using the building blocks provided by ``lib_xua``.

This could be for a number of reasons, adding complex DSP, merging with some other functionality
etc. This section describes these building blocks and their use.

The bundled ``examples/app_xua`` application defines
``EXCLUDE_USB_AUDIO_MAIN`` and supplies its own ``main()`` to connect the
library components.

.. toctree::

    Core hardware resources <using_adv_core_hw>
    Running the core components <using_adv_core_comp>
    I2S/TDM <using_adv_i2s>
    Mixer <using_adv_mixer>




