# SPDX-License-Identifier: GPL-3.0-or-later
"""Windows 10/11 DWM blur/acrylic, rounded window hit-test mask, and non-activating dialog helpers."""
from __future__ import annotations
import ctypes
from ctypes import wintypes
import sys
from PySide6.QtCore import Qt, QRectF
from PySide6.QtGui import QPainterPath, QRegion, QWindow

IS_WINDOWS = sys.platform == "win32"

_GWL_EXSTYLE = -20
_WS_EX_TOOLWINDOW = 0x00000080
_WS_EX_NOACTIVATE = 0x08000000
_SWP_NOSIZE = 0x0001
_SWP_NOMOVE = 0x0002
_SWP_NOZORDER = 0x0004
_SWP_FRAMECHANGED = 0x0020

_DWMWA_WINDOW_CORNER_PREFERENCE = 33
_DWMWCP_ROUND = 2


class _ACCENT_POLICY(ctypes.Structure):
    _fields_ = [
        ("AccentState", ctypes.c_int),
        ("AccentFlags", ctypes.c_int),
        ("GradientColor", ctypes.c_uint32),
        ("AnimationId", ctypes.c_int),
    ]


class _WINDOWCOMPOSITIONATTRIBDATA(ctypes.Structure):
    _fields_ = [
        ("Attribute", ctypes.c_int),
        ("Data", ctypes.POINTER(_ACCENT_POLICY)),
        ("SizeOfData", ctypes.c_size_t),
    ]


def rounded_qregion(rect: QRectF, radius: float, steps: int = 8) -> QRegion:
    """Build a crisp rounded-rectangle QRegion without heavy bitmap allocations."""
    x = int(round(rect.x()))
    y = int(round(rect.y()))
    w = max(1, int(round(rect.width())))
    h = max(1, int(round(rect.height())))
    r = max(0.0, min(float(radius), w / 2.0, h / 2.0))
    if r < 2.0:
        return QRegion(x, y, w, h)
    path = QPainterPath()
    path.addRoundedRect(QRectF(x, y, w, h), r, r)
    poly = path.toFillPolygon().toPolygon()
    reg = QRegion(poly)
    if reg.isEmpty():
        return QRegion(x, y, w, h)
    return reg


def apply_window_mask(win: QWindow | None, rect: QRectF | None, radius: float = 24.0) -> None:
    """Clip input & compositing strictly to the drawn glass capsule/island contour."""
    if win is None:
        return
    if rect is None or rect.width() < 2 or rect.height() < 2:
        win.setMask(QRegion())
        return
    try:
        win.setMask(rounded_qregion(rect, radius))
    except Exception:
        pass


def apply_win32_window_flags(win: QWindow | None, *, tool_window: bool = True, no_activate: bool = False) -> None:
    if not IS_WINDOWS or win is None:
        return
    try:
        hwnd = int(win.winId())
        if not hwnd:
            return
        user32 = ctypes.windll.user32
        get_ex = getattr(user32, "GetWindowLongPtrW", user32.GetWindowLongW)
        set_ex = getattr(user32, "SetWindowLongPtrW", user32.SetWindowLongW)
        get_ex.restype = ctypes.c_ssize_t
        set_ex.argtypes = [wintypes.HWND, ctypes.c_int, ctypes.c_ssize_t]
        ex = int(get_ex(wintypes.HWND(hwnd), _GWL_EXSTYLE))
        new_ex = ex
        if tool_window:
            new_ex |= _WS_EX_TOOLWINDOW
        if no_activate:
            new_ex |= _WS_EX_NOACTIVATE
        else:
            new_ex &= ~_WS_EX_NOACTIVATE
        if new_ex != ex:
            set_ex(wintypes.HWND(hwnd), _GWL_EXSTYLE, new_ex)
            user32.SetWindowPos(wintypes.HWND(hwnd), 0, 0, 0, 0, 0, _SWP_NOSIZE | _SWP_NOMOVE | _SWP_NOZORDER | _SWP_FRAMECHANGED)
    except Exception:
        pass


def apply_behind_blur(win: QWindow | None, enabled: bool, acrylic: bool = False) -> bool:
    """Enable native Windows DWM acrylic / blur-behind without disturbing transparent rounded QRegions."""
    if not IS_WINDOWS or win is None:
        return False
    try:
        hwnd = int(win.winId())
        if not hwnd:
            return False
        user32 = ctypes.windll.user32
        dwmapi = ctypes.windll.dwmapi
        try:
            pref = ctypes.c_int(_DWMWCP_ROUND)
            dwmapi.DwmSetWindowAttribute(wintypes.HWND(hwnd), _DWMWA_WINDOW_CORNER_PREFERENCE, ctypes.byref(pref), ctypes.sizeof(pref))
        except Exception:
            pass
        set_attr = getattr(user32, "SetWindowCompositionAttribute", None)
        if set_attr is None:
            return False
        policy = _ACCENT_POLICY()
        if enabled:
            # Dark frosted tint (ABGR: 0x66121216) when acrylic enabled; clean blur-behind otherwise.
            policy.AccentState = 4 if acrylic else 3
            policy.AccentFlags = 2
            policy.GradientColor = 0x66161212 if acrylic else 0
        else:
            policy.AccentState = 0
            policy.AccentFlags = 0
            policy.GradientColor = 0
        data = _WINDOWCOMPOSITIONATTRIBDATA()
        data.Attribute = 19  # WCA_ACCENT_POLICY
        data.Data = ctypes.pointer(policy)
        data.SizeOfData = ctypes.sizeof(policy)
        return bool(set_attr(wintypes.HWND(hwnd), ctypes.byref(data)))
    except Exception:
        return False
