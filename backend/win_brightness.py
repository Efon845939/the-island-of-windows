# SPDX-License-Identifier: GPL-3.0-or-later
"""Windows display brightness backend (WMI laptop panel + dxva2 DDC/CI + GDI gamma ramp fallback)."""
from __future__ import annotations
import ctypes
from ctypes import wintypes
import subprocess
import sys

from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, resolve_bin


class _PHYSICAL_MONITOR(ctypes.Structure):
    _fields_ = [
        ("hPhysicalMonitor", wintypes.HANDLE),
        ("szPhysicalMonitorDescription", ctypes.c_wchar * 128),
    ]


class WinBrightnessBackend:
    def __init__(self) -> None:
        self._percent = 75
        self._method = "gamma"

    def _wmi_get(self) -> int | None:
        if not IS_WINDOWS:
            return None
        try:
            res = subprocess.run(
                [resolve_bin("powershell"), "-NoProfile", "-Command",
                 "(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness | Select-Object -First 1 -ExpandProperty CurrentBrightness)"],
                capture_output=True, text=True, timeout=2.5, creationflags=CREATE_NO_WINDOW
            )
            txt = (res.stdout or "").strip()
            if res.returncode == 0 and txt.isdigit():
                self._method = "wmi"
                return max(0, min(100, int(txt)))
        except Exception:
            pass
        return None

    def _wmi_set(self, pct: int) -> bool:
        if not IS_WINDOWS:
            return False
        try:
            res = subprocess.run(
                [resolve_bin("powershell"), "-NoProfile", "-Command",
                 f"(Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods | Select-Object -First 1) | Invoke-CimMethod -MethodName WmiSetBrightness -Arguments @{{Timeout=1;Brightness={pct}}}"],
                capture_output=True, text=True, timeout=2.5, creationflags=CREATE_NO_WINDOW
            )
            return res.returncode == 0
        except Exception:
            return False

    def _dxva2_get(self) -> int | None:
        if not IS_WINDOWS:
            return None
        try:
            user32 = ctypes.windll.user32
            dxva2 = ctypes.windll.dxva2
            hmon = user32.MonitorFromPoint(wintypes.POINT(10, 10), 1)
            cnt = wintypes.DWORD(0)
            if not dxva2.GetNumberOfPhysicalMonitorsFromHMONITOR(hmon, ctypes.byref(cnt)) or cnt.value < 1:
                return None
            arr = (_PHYSICAL_MONITOR * cnt.value)()
            if not dxva2.GetPhysicalMonitorsFromHMONITOR(hmon, cnt.value, arr):
                return None
            try:
                mn, cur, mx = wintypes.DWORD(0), wintypes.DWORD(0), wintypes.DWORD(0)
                if dxva2.GetMonitorBrightness(arr[0].hPhysicalMonitor, ctypes.byref(mn), ctypes.byref(cur), ctypes.byref(mx)) and mx.value > mn.value:
                    self._method = "ddc"
                    return max(0, min(100, int(round((cur.value - mn.value) / (mx.value - mn.value) * 100))))
            finally:
                dxva2.DestroyPhysicalMonitors(cnt.value, arr)
        except Exception:
            pass
        return None

    def _dxva2_set(self, pct: int) -> bool:
        if not IS_WINDOWS:
            return False
        try:
            user32 = ctypes.windll.user32
            dxva2 = ctypes.windll.dxva2
            hmon = user32.MonitorFromPoint(wintypes.POINT(10, 10), 1)
            cnt = wintypes.DWORD(0)
            if not dxva2.GetNumberOfPhysicalMonitorsFromHMONITOR(hmon, ctypes.byref(cnt)) or cnt.value < 1:
                return False
            arr = (_PHYSICAL_MONITOR * cnt.value)()
            if not dxva2.GetPhysicalMonitorsFromHMONITOR(hmon, cnt.value, arr):
                return False
            try:
                mn, cur, mx = wintypes.DWORD(0), wintypes.DWORD(0), wintypes.DWORD(0)
                if dxva2.GetMonitorBrightness(arr[0].hPhysicalMonitor, ctypes.byref(mn), ctypes.byref(cur), ctypes.byref(mx)) and mx.value > mn.value:
                    target = int(round(mn.value + (mx.value - mn.value) * (pct / 100.0)))
                    return bool(dxva2.SetMonitorBrightness(arr[0].hPhysicalMonitor, target))
            finally:
                dxva2.DestroyPhysicalMonitors(cnt.value, arr)
        except Exception:
            pass
        return False

    def _gamma_set(self, pct: int) -> bool:
        if not IS_WINDOWS:
            self._percent = pct
            return True
        try:
            user32 = ctypes.windll.user32
            gdi32 = ctypes.windll.gdi32
            hdc = user32.GetDC(None)
            if not hdc:
                return False
            try:
                scale = max(0.20, min(1.0, pct / 100.0))
                ramp = (ctypes.c_uint16 * (3 * 256))()
                for i in range(256):
                    val = min(65535, int(round(i * 257 * scale)))
                    ramp[i] = val
                    ramp[256 + i] = val
                    ramp[512 + i] = val
                ok = bool(gdi32.SetDeviceGammaRamp(hdc, ramp))
                if ok:
                    self._method = "gamma"
                return ok
            finally:
                user32.ReleaseDC(None, hdc)
        except Exception:
            return False

    def get_percent(self) -> int:
        if not IS_WINDOWS:
            return self._percent
        w = self._wmi_get()
        if w is not None:
            self._percent = w
            return w
        d = self._dxva2_get()
        if d is not None:
            self._percent = d
            return d
        return self._percent

    def set_percent(self, pct: int) -> int:
        val = max(1, min(100, int(round(float(pct)))))
        if not IS_WINDOWS:
            self._percent = val
            return val
        if self._method == "wmi" and self._wmi_set(val):
            self._percent = val
            return val
        if self._method == "ddc" and self._dxva2_set(val):
            self._percent = val
            return val
        if self._wmi_set(val):
            self._method = "wmi"
            self._percent = val
            return val
        if self._dxva2_set(val):
            self._method = "ddc"
            self._percent = val
            return val
        self._gamma_set(val)
        self._percent = val
        return val
