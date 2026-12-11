.. _sec_api_component:

Component API
=============

The following functions can be called from the top level main of an
application and implement the various components described in
:ref:`usb_audio_sec_architecture`.

The enabled IN endpoints appear in ``c_ep_in`` in this order:

* Endpoint 0 (in)
* Audio IN endpoint (if input enabled)
* Audio Feedback endpoint (if output is enabled and either input is disabled
  or explicit feedback is forced)
* Audio interrupt/status endpoint (if S/PDIF or ADAT receive is enabled)
* MIDI IN endpoint (if MIDI enabled)
* HID IN endpoint (if HID enabled)
* Application-defined IN endpoints

The enabled OUT endpoints appear in ``c_ep_out`` in this order:

* Endpoint 0 (out)
* Audio OUT endpoint (if output enabled)
* MIDI OUT endpoint (if MIDI enabled)
* HID OUT endpoint (if HID is enabled and requires a separate OUT endpoint)
* Application-defined OUT endpoints

Use the ``ENDPOINT_NUMBER_IN_*`` and ``ENDPOINT_NUMBER_OUT_*`` constants
from ``xua_conf_default.h`` to index the arrays. Numeric indices depend
on which features are enabled.

.. doxygenfunction:: XUA_Endpoint0

.. doxygenfunction:: XUA_Buffer

.. doxygenfunction:: XUA_AudioHub

.. doxygenfunction:: mixer

.. doxygenfunction:: clockGen

.. doxygenfunction:: usb_midi

.. doxygenfunction:: mic_array_task
