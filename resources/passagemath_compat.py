#!/usr/bin/env python3
"""Compatibility alias for the passagemath wheel family.

The passagemath distributions deliberately expose their APIs through the
``sage`` namespace (``sage.all``, ``sage.*``) and through ``passagemath_*``
modules; there is no top-level ``passagemath`` package on PyPI.  This tiny
shim lets ``import passagemath`` reach the fully populated ``sage.all``
namespace without shadowing any real module.
"""

import sys as _sys

import sage.all as _sage_all

_sys.modules[__name__] = _sage_all
