# SPDX-License-Identifier: GPL-3.0-or-later
"""Pure-ctypes Windows Core Audio (MMDeviceEnumerator + IAudioEndpointVolume + IAudioSessionManager2) backend."""
from __future__ import annotations
import ctypes
from ctypes import POINTER, byref, c_float, c_int, c_uint32, c_ulong, c_void_p, c_wchar_p
import os
from pathlib import Path
import sys

IS_WINDOWS = sys.platform == "win32"


class _GUID(ctypes.Structure):
    _fields_ = [
        ("Data1", c_uint32),
        ("Data2", ctypes.c_uint16),
        ("Data3", ctypes.c_uint16),
        ("Data4", ctypes.c_ubyte * 8),
    ]

    @classmethod
    def from_str(cls, s: str) -> "_GUID":
        s = s.strip().strip("{}")
        parts = s.split("-")
        d1 = int(parts[0], 16)
        d2 = int(parts[1], 16)
        d3 = int(parts[2], 16)
        b = bytes.fromhex(parts[3] + parts[4])
        arr = (ctypes.c_ubyte * 8)(*b)
        return cls(d1, d2, d3, arr)


CLSID_MMDeviceEnumerator = _GUID.from_str("BCDE0395-E52F-467C-8E3D-C4579291692E")
IID_IMMDeviceEnumerator = _GUID.from_str("A95664D2-9614-4F35-A746-DE8DB63617E6")
IID_IAudioEndpointVolume = _GUID.from_str("5CDF2C82-841E-4546-9722-0CF74078229A")
IID_IAudioSessionManager2 = _GUID.from_str("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F")
IID_IAudioSessionControl2 = _GUID.from_str("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D")
IID_ISimpleAudioVolume = _GUID.from_str("87CE5498-68D6-44E5-9215-6DA47EF883D8")
PKEY_Device_FriendlyName_FMTID = _GUID.from_str("A45C254E-DF1C-4EFD-8020-67D146A850E0")


class _PROPERTYKEY(ctypes.Structure):
    _fields_ = [("fmtid", _GUID), ("pid", c_uint32)]


class _PROPVARIANT_UNION(ctypes.Union):
    _fields_ = [("pwszVal", c_wchar_p), ("raw", ctypes.c_ubyte * 16)]


class _PROPVARIANT(ctypes.Structure):
    _fields_ = [
        ("vt", ctypes.c_uint16),
        ("wReserved1", ctypes.c_uint16),
        ("wReserved2", ctypes.c_uint16),
        ("wReserved3", ctypes.c_uint16),
        ("data", _PROPVARIANT_UNION),
    ]


def _vtbl(ptr: c_void_p) -> ctypes.POINTER(c_void_p):
    return ctypes.cast(ptr, POINTER(POINTER(c_void_p))).contents


def _com_call(ptr: c_void_p, slot: int, restype, argtypes: list, *args):
    fn_type = ctypes.WINFUNCTYPE(restype, c_void_p, *argtypes) if IS_WINDOWS else ctypes.CFUNCTYPE(restype, c_void_p, *argtypes)
    fn = ctypes.cast(_vtbl(ptr)[slot], fn_type)
    return fn(ptr, *args)


def _release(ptr: c_void_p | None) -> None:
    if ptr:
        try:
            _com_call(ptr, 2, c_ulong, [])
        except Exception:
            pass


def _process_label(pid: int) -> tuple[str, str]:
    if pid <= 0:
        return ("", "")
    try:
        import psutil
        p = psutil.Process(pid)
        name = p.name() or ""
        stem = Path(name).stem
        return (stem, name)
    except Exception:
        return ("", "")


class WinAudioBackend:
    """Thread-safe Windows Core Audio controller with friendly device/app names."""

    def __init__(self) -> None:
        self._cached = {
            "available": False,
            "percent": 50,
            "muted": False,
            "description": "Default Audio",
            "micAvailable": False,
            "micPercent": 100,
            "micMuted": False,
            "micDescription": "Default Microphone",
        }

    def _coinit(self) -> bool:
        if not IS_WINDOWS:
            return False
        try:
            hr = ctypes.windll.ole32.CoInitializeEx(None, 0x0)  # COINIT_MULTITHREADED
            return hr >= 0 or hr == -2147417850  # S_OK, S_FALSE, or RPC_E_CHANGED_MODE
        except Exception:
            return False

    def _default_endpoint(self, flow: int):
        ole32 = ctypes.windll.ole32
        enum_ptr = c_void_p()
        hr = ole32.CoCreateInstance(
            byref(CLSID_MMDeviceEnumerator), None, 0x17,
            byref(IID_IMMDeviceEnumerator), byref(enum_ptr)
        )
        if hr < 0 or not enum_ptr:
            return None, None
        dev_ptr = c_void_p()
        hr2 = _com_call(enum_ptr, 4, ctypes.c_long, [c_int, c_int, POINTER(c_void_p)], flow, 0, byref(dev_ptr))
        if hr2 < 0 or not dev_ptr:
            _release(enum_ptr)
            return None, None
        return enum_ptr, dev_ptr

    def _device_name(self, dev_ptr: c_void_p, fallback: str) -> str:
        store = c_void_p()
        try:
            hr = _com_call(dev_ptr, 4, ctypes.c_long, [c_uint32, POINTER(c_void_p)], 0, byref(store))
            if hr >= 0 and store:
                pk = _PROPERTYKEY(PKEY_Device_FriendlyName_FMTID, 14)
                pv = _PROPVARIANT()
                hr2 = _com_call(store, 5, ctypes.c_long, [POINTER(_PROPERTYKEY), POINTER(_PROPVARIANT)], byref(pk), byref(pv))
                if hr2 >= 0 and pv.vt == 31 and pv.data.pwszVal:
                    val = str(pv.data.pwszVal)
                    try:
                        ctypes.windll.ole32.PropVariantClear(byref(pv))
                    except Exception:
                        pass
                    return val
        except Exception:
            pass
        finally:
            _release(store)
        return fallback

    def _endpoint_volume(self, dev_ptr: c_void_p):
        ep = c_void_p()
        hr = _com_call(dev_ptr, 3, ctypes.c_long, [POINTER(_GUID), c_uint32, c_void_p, POINTER(c_void_p)], byref(IID_IAudioEndpointVolume), 0x17, None, byref(ep))
        if hr < 0 or not ep:
            return None
        return ep

    def get_state(self) -> dict[str, object]:
        if not IS_WINDOWS:
            return dict(self._cached)
        self._coinit()
        res = dict(self._cached)
        for flow, avail_k, pct_k, mute_k, desc_k, fb in (
            (0, "available", "percent", "muted", "description", "Speakers"),
            (1, "micAvailable", "micPercent", "micMuted", "micDescription", "Microphone"),
        ):
            enum_p, dev_p = self._default_endpoint(flow)
            if not dev_p:
                continue
            ep = None
            try:
                ep = self._endpoint_volume(dev_p)
                if ep:
                    lvl = c_float(0.0)
                    mt = c_int(0)
                    _com_call(ep, 9, ctypes.c_long, [POINTER(c_float)], byref(lvl))
                    _com_call(ep, 15, ctypes.c_long, [POINTER(c_int)], byref(mt))
                    res[avail_k] = True
                    res[pct_k] = max(0, min(100, int(round(lvl.value * 100.0))))
                    res[mute_k] = bool(mt.value)
                    res[desc_k] = self._device_name(dev_p, fb)
            except Exception:
                pass
            finally:
                _release(ep)
                _release(dev_p)
                _release(enum_p)
        self._cached = res
        return res

    def set_volume(self, percent: int, flow: int = 0) -> bool:
        pct = max(0, min(100, int(round(float(percent)))))
        if not IS_WINDOWS:
            self._cached["percent" if flow == 0 else "micPercent"] = pct
            return True
        self._coinit()
        enum_p, dev_p = self._default_endpoint(flow)
        if not dev_p:
            return False
        ep = None
        try:
            ep = self._endpoint_volume(dev_p)
            if not ep:
                return False
            hr = _com_call(ep, 7, ctypes.c_long, [c_float, c_void_p], c_float(pct / 100.0), None)
            if flow == 0:
                self._cached["percent"] = pct
            else:
                self._cached["micPercent"] = pct
            return hr >= 0
        except Exception:
            return False
        finally:
            _release(ep)
            _release(dev_p)
            _release(enum_p)

    def toggle_mute(self, flow: int = 0) -> bool:
        st = self.get_state()
        cur = bool(st["muted" if flow == 0 else "micMuted"])
        want = not cur
        if not IS_WINDOWS:
            self._cached["muted" if flow == 0 else "micMuted"] = want
            return True
        self._coinit()
        enum_p, dev_p = self._default_endpoint(flow)
        if not dev_p:
            return False
        ep = None
        try:
            ep = self._endpoint_volume(dev_p)
            if not ep:
                return False
            hr = _com_call(ep, 14, ctypes.c_long, [c_int, c_void_p], c_int(1 if want else 0), None)
            return hr >= 0
        except Exception:
            return False
        finally:
            _release(ep)
            _release(dev_p)
            _release(enum_p)

    def list_sessions(self) -> list[dict[str, object]]:
        if not IS_WINDOWS:
            return []
        self._coinit()
        enum_p, dev_p = self._default_endpoint(0)
        if not dev_p:
            return []
        mgr = c_void_p()
        ses_enum = c_void_p()
        items: list[dict[str, object]] = []
        try:
            hr = _com_call(dev_p, 3, ctypes.c_long, [POINTER(_GUID), c_uint32, c_void_p, POINTER(c_void_p)], byref(IID_IAudioSessionManager2), 0x17, None, byref(mgr))
            if hr < 0 or not mgr:
                return []
            hr2 = _com_call(mgr, 5, ctypes.c_long, [POINTER(c_void_p)], byref(ses_enum))
            if hr2 < 0 or not ses_enum:
                return []
            cnt = c_int(0)
            _com_call(ses_enum, 3, ctypes.c_long, [POINTER(c_int)], byref(cnt))
            for i in range(max(0, cnt.value)):
                ctrl = c_void_p()
                ctrl2 = c_void_p()
                sav = c_void_p()
                try:
                    if _com_call(ses_enum, 4, ctypes.c_long, [c_int, POINTER(c_void_p)], i, byref(ctrl)) < 0 or not ctrl:
                        continue
                    state = c_int(0)
                    _com_call(ctrl, 3, ctypes.c_long, [POINTER(c_int)], byref(state))
                    if state.value == 2:  # Expired
                        continue
                    pid = c_uint32(0)
                    if _com_call(ctrl, 0, ctypes.c_long, [POINTER(_GUID), POINTER(c_void_p)], byref(IID_IAudioSessionControl2), byref(ctrl2)) >= 0 and ctrl2:
                        _com_call(ctrl2, 14, ctypes.c_long, [POINTER(c_uint32)], byref(pid))
                    if _com_call(ctrl, 0, ctypes.c_long, [POINTER(_GUID), POINTER(c_void_p)], byref(IID_ISimpleAudioVolume), byref(sav)) < 0 or not sav:
                        continue
                    lvl = c_float(1.0)
                    mt = c_int(0)
                    _com_call(sav, 4, ctypes.c_long, [POINTER(c_float)], byref(lvl))
                    _com_call(sav, 6, ctypes.c_long, [POINTER(c_int)], byref(mt))
                    disp_ptr = c_wchar_p()
                    _com_call(ctrl, 4, ctypes.c_long, [POINTER(c_wchar_p)], byref(disp_ptr))
                    disp = str(disp_ptr.value or "")
                    if disp_ptr.value:
                        ctypes.windll.ole32.CoTaskMemFree(disp_ptr)
                    stem, proc_name = _process_label(int(pid.value))
                    if int(pid.value) == os.getpid():
                        continue
                    title = stem or disp.replace("@%SystemRoot%\\System32\\AudioSrv.Dll,-202", "System") or f"PID {pid.value}"
                    items.append({
                        "id": str(pid.value),
                        "pid": int(pid.value),
                        "name": title,
                        "app": proc_name or title,
                        "percent": max(0, min(150, int(round(lvl.value * 100.0)))),
                        "muted": bool(mt.value),
                        "active": state.value == 1,
                    })
                except Exception:
                    pass
                finally:
                    _release(sav)
                    _release(ctrl2)
                    _release(ctrl)
        finally:
            _release(ses_enum)
            _release(mgr)
            _release(dev_p)
            _release(enum_p)
        return items

    def set_session_volume(self, pid_str: str, percent: int | None = None, toggle_mute: bool = False) -> bool:
        if not IS_WINDOWS:
            return False
        try:
            target_pid = int(pid_str)
        except Exception:
            return False
        self._coinit()
        enum_p, dev_p = self._default_endpoint(0)
        if not dev_p:
            return False
        mgr = c_void_p()
        ses_enum = c_void_p()
        updated = False
        try:
            if _com_call(dev_p, 3, ctypes.c_long, [POINTER(_GUID), c_uint32, c_void_p, POINTER(c_void_p)], byref(IID_IAudioSessionManager2), 0x17, None, byref(mgr)) < 0 or not mgr:
                return False
            if _com_call(mgr, 5, ctypes.c_long, [POINTER(c_void_p)], byref(ses_enum)) < 0 or not ses_enum:
                return False
            cnt = c_int(0)
            _com_call(ses_enum, 3, ctypes.c_long, [POINTER(c_int)], byref(cnt))
            for i in range(max(0, cnt.value)):
                ctrl = c_void_p()
                ctrl2 = c_void_p()
                sav = c_void_p()
                try:
                    if _com_call(ses_enum, 4, ctypes.c_long, [c_int, POINTER(c_void_p)], i, byref(ctrl)) < 0 or not ctrl:
                        continue
                    pid = c_uint32(0)
                    if _com_call(ctrl, 0, ctypes.c_long, [POINTER(_GUID), POINTER(c_void_p)], byref(IID_IAudioSessionControl2), byref(ctrl2)) >= 0 and ctrl2:
                        _com_call(ctrl2, 14, ctypes.c_long, [POINTER(c_uint32)], byref(pid))
                    if int(pid.value) != target_pid:
                        continue
                    if _com_call(ctrl, 0, ctypes.c_long, [POINTER(_GUID), POINTER(c_void_p)], byref(IID_ISimpleAudioVolume), byref(sav)) < 0 or not sav:
                        continue
                    if percent is not None:
                        p = max(0, min(100, int(round(float(percent)))))
                        _com_call(sav, 3, ctypes.c_long, [c_float, c_void_p], c_float(p / 100.0), None)
                        updated = True
                    if toggle_mute:
                        mt = c_int(0)
                        _com_call(sav, 6, ctypes.c_long, [POINTER(c_int)], byref(mt))
                        _com_call(sav, 5, ctypes.c_long, [c_int, c_void_p], c_int(0 if mt.value else 1), None)
                        updated = True
                except Exception:
                    pass
                finally:
                    _release(sav)
                    _release(ctrl2)
                    _release(ctrl)
        finally:
            _release(ses_enum)
            _release(mgr)
            _release(dev_p)
            _release(enum_p)
        return updated
