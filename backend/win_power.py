# SPDX-License-Identifier: GPL-3.0-or-later
"""Windows battery status, power profiles (powercfg), keep-awake, lock screen, and display standby."""
from __future__ import annotations
import ctypes
from ctypes import wintypes
import re
import subprocess

from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, resolve_bin

_GUID_POWER_SAVER = "a1841308-3541-4fab-bc81-f71556f20b4a"
_GUID_BALANCED = "381b4222-f694-41f0-9685-ff5bb260df2e"
_GUID_HIGH_PERF = "8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"

_ES_CONTINUOUS = 0x80000000
_ES_SYSTEM_REQUIRED = 0x00000001
_ES_DISPLAY_REQUIRED = 0x00000002


class _SYSTEM_POWER_STATUS(ctypes.Structure):
    _fields_ = [
        ("ACLineStatus", ctypes.c_ubyte),
        ("BatteryFlag", ctypes.c_ubyte),
        ("BatteryLifePercent", ctypes.c_ubyte),
        ("SystemStatusFlag", ctypes.c_ubyte),
        ("BatteryLifeTime", wintypes.DWORD),
        ("BatteryFullLifeTime", wintypes.DWORD),
    ]


class WinPowerBackend:
    def __init__(self) -> None:
        self._inhibited = False
        self._active_profile = "balanced"

    @property
    def keep_awake(self) -> bool:
        return self._inhibited

    def battery_status(self) -> dict[str, object]:
        if not IS_WINDOWS:
            return {"present": True, "level": 88, "charging": False, "status": "Discharging", "acOnline": False, "saver": False}
        try:
            st = _SYSTEM_POWER_STATUS()
            if ctypes.windll.kernel32.GetSystemPowerStatus(ctypes.byref(st)):
                no_bat = (st.BatteryFlag & 128) != 0 or st.BatteryLifePercent == 255
                ac = st.ACLineStatus == 1
                charging = ac and (st.BatteryFlag & 8) != 0
                pct = 100 if no_bat else max(0, min(100, int(st.BatteryLifePercent)))
                status = "No Battery" if no_bat else ("Charging" if charging else ("AC" if ac else "Discharging"))
                return {
                    "present": not no_bat,
                    "level": pct,
                    "charging": charging,
                    "status": status,
                    "acOnline": ac,
                    "saver": bool(st.SystemStatusFlag & 1),
                }
        except Exception:
            pass
        return {"present": False, "level": 100, "charging": True, "status": "AC", "acOnline": True, "saver": False}

    def active_profile(self) -> str:
        if not IS_WINDOWS:
            return self._active_profile
        try:
            res = subprocess.run([resolve_bin("powercfg"), "/getactivescheme"], capture_output=True, text=True, timeout=2, creationflags=CREATE_NO_WINDOW)
            txt = (res.stdout or "").lower()
            if _GUID_POWER_SAVER in txt or "saver" in txt or "tasarruf" in txt:
                return "power-saver"
            if _GUID_HIGH_PERF in txt or "high" in txt or "yüksek" in txt or "ultimate" in txt:
                return "performance"
        except Exception:
            pass
        return "balanced"

    def set_profile(self, profile: str) -> str:
        p = str(profile or "balanced").lower()
        guid = _GUID_POWER_SAVER if "saver" in p or "quiet" in p else (_GUID_HIGH_PERF if "perf" in p else _GUID_BALANCED)
        self._active_profile = "power-saver" if guid == _GUID_POWER_SAVER else ("performance" if guid == _GUID_HIGH_PERF else "balanced")
        if not IS_WINDOWS:
            return self._active_profile
        try:
            out = subprocess.run([resolve_bin("powercfg"), "/list"], capture_output=True, text=True, timeout=2, creationflags=CREATE_NO_WINDOW).stdout or ""
            if guid not in out.lower():
                # Pick matching scheme GUID from `powercfg /list` if hidden
                for m in re.finditer(r"([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\s*\(([^)]+)\)", out, re.I):
                    g, label = m.group(1).lower(), m.group(2).lower()
                    if self._active_profile == "power-saver" and ("saver" in label or "tasarruf" in label):
                        guid = g; break
                    if self._active_profile == "performance" and ("high" in label or "yüksek" in label or "ultimate" in label):
                        guid = g; break
                    if self._active_profile == "balanced" and ("balanced" in label or "dengeli" in label):
                        guid = g; break
            subprocess.run([resolve_bin("powercfg"), "/setactive", guid], capture_output=True, timeout=2, creationflags=CREATE_NO_WINDOW)
        except Exception:
            pass
        return self._active_profile

    def set_keep_awake(self, enabled: bool) -> bool:
        self._inhibited = bool(enabled)
        if not IS_WINDOWS:
            return self._inhibited
        try:
            flags = _ES_CONTINUOUS | (_ES_SYSTEM_REQUIRED | _ES_DISPLAY_REQUIRED if self._inhibited else 0)
            ctypes.windll.kernel32.SetThreadExecutionState(flags)
        except Exception:
            pass
        return self._inhibited

    def lock_screen(self) -> bool:
        if not IS_WINDOWS:
            return True
        try:
            return bool(ctypes.windll.user32.LockWorkStation())
        except Exception:
            return False

    def screen_off(self) -> bool:
        if not IS_WINDOWS:
            return True
        try:
            ctypes.windll.user32.SendMessageW(0xFFFF, 0x0112, 0xF170, 2)
            return True
        except Exception:
            return False
