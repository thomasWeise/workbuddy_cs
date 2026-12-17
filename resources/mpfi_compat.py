#!/usr/bin/env python3
"""Small ctypes binding for the system MPFI interval library.

There is no maintained Python binding for MPFI on PyPI (the ``mpfi`` package
there is an unrelated actuarial-file reader).  This module exposes the core
interval operations directly from libmpfi.so.0, installed via libmpfi-dev.
"""

from __future__ import annotations

import ctypes

_LIB = ctypes.CDLL("libmpfi.so.0")


class _MPFR(ctypes.Structure):
    _fields_ = [
        ("prec", ctypes.c_long),
        ("sign", ctypes.c_int),
        ("exp", ctypes.c_long),
        ("limbs", ctypes.POINTER(ctypes.c_ulong)),
    ]


class Interval(ctypes.Structure):
    """A multiple-precision interval with independently rounded bounds."""

    _fields_ = [("left", _MPFR), ("right", _MPFR)]
    _lib = _LIB

    def __init__(self, low=None, high=None, precision: int = 128):
        ctypes.Structure.__init__(self)
        self._precision = int(precision)
        self._lib.mpfi_init2(ctypes.byref(self), self._precision)
        if low is not None:
            self.set(low, high)

    def __del__(self):
        try:
            self._lib.mpfi_clear(ctypes.byref(self))
        except Exception:
            pass

    def set(self, low, high=None) -> "Interval":
        upper = low if high is None else high
        self._lib.mpfr_set_d(ctypes.byref(self.left), float(low), 0)
        self._lib.mpfr_set_d(ctypes.byref(self.right), float(upper), 0)
        return self

    @property
    def low(self) -> float:
        return self._lib.mpfr_get_d(ctypes.byref(self.left), 0)

    @property
    def high(self) -> float:
        return self._lib.mpfr_get_d(ctypes.byref(self.right), 0)

    def _binary(self, other: "Interval", func) -> "Interval":
        if not isinstance(other, Interval):
            other = Interval(other, precision=self._precision)
        value = Interval(precision=self._precision)
        func(ctypes.byref(value), ctypes.byref(self), ctypes.byref(other))
        return value

    def __add__(self, other) -> "Interval":
        return self._binary(other, self._lib.mpfi_add)

    def __sub__(self, other) -> "Interval":
        return self._binary(other, self._lib.mpfi_sub)

    def __mul__(self, other) -> "Interval":
        return self._binary(other, self._lib.mpfi_mul)

    def __repr__(self) -> str:
        return f"Interval([{self.low!r}, {self.high!r}], prec={self._precision})"


_LIB.mpfi_init2.argtypes = [ctypes.POINTER(Interval), ctypes.c_long]
_LIB.mpfi_clear.argtypes = [ctypes.POINTER(Interval)]
_LIB.mpfi_set_d.argtypes = [ctypes.POINTER(Interval), ctypes.c_double]
for _name in ("mpfi_add", "mpfi_sub", "mpfi_mul"):
    getattr(_LIB, _name).argtypes = [ctypes.POINTER(Interval)] * 3
_LIB.mpfr_set_d.argtypes = [ctypes.POINTER(_MPFR), ctypes.c_double, ctypes.c_int]
_LIB.mpfr_get_d.argtypes = [ctypes.POINTER(_MPFR), ctypes.c_int]
_LIB.mpfr_get_d.restype = ctypes.c_double

__all__ = ["Interval"]
