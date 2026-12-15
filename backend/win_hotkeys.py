# SPDX-License-Identifier: GPL-3.0-or-later
"""Native Windows global hotkeys via RegisterHotKey with strict OS-conflict rejection."""
from __future__ import annotations

import ctypes
from ctypes import wintypes
import sys
from typing import Callable

from PySide6.QtCore import QAbstractNativeEventFilter, QObject

IS_WINDOWS = sys.platform == "win32"

_MOD_ALT = 0x0001
_MOD_CONTROL = 0x0002
_MOD_SHIFT = 0x0004
_MOD_WIN = 0x0008
_MOD_NOREPEAT = 0x4000
_WM_HOTKEY = 0x0312

_KEY_MAP = {
    "SPACE": 0x20,
    "TAB": 0x09,
    ".": 0xBE,
    "PERIOD": 0xBE,
    ",": 0xBC,
    "COMMA": 0xBC,
    ";": 0xBA,
    "SEMICOLON": 0xBA,
    "/": 0xBF,
    "PGUP": 0x21,
    "PAGEUP": 0x21,
    "PGDN": 0x22,
    "PAGEDOWN": 0x22,
    "ESC": 0x1B,
    "DEL": 0x2E,
    "F4": 0x73,
}

# Exact (base_mods, vk) combinations reserved by Windows 10/11 Shell, DWM, IME, or PowerToys.
_RESERVED_WINDOWS_COMBOS: set[tuple[int, int]] = {
    (_MOD_ALT, 0x20),                    # Alt+Space (Active window System menu / PowerToys)
    (_MOD_CONTROL, 0x20),                # Ctrl+Space (Windows CJK IME toggle / IDE)
    (_MOD_ALT, 0x09),                    # Alt+Tab (Task switcher)
    (_MOD_ALT | _MOD_SHIFT, 0x09),       # Alt+Shift+Tab
    (_MOD_CONTROL | _MOD_ALT, 0x09),     # Ctrl+Alt+Tab (Sticky Task switcher)
    (_MOD_CONTROL | _MOD_ALT | _MOD_SHIFT, 0x09),
    (_MOD_ALT, 0x73),                    # Alt+F4 (Close window)
    (_MOD_ALT, 0x1B),                    # Alt+Esc (Cycle windows)
    (_MOD_CONTROL | _MOD_SHIFT, 0x1B),   # Ctrl+Shift+Esc (Task Manager)
    (_MOD_CONTROL | _MOD_ALT, 0x2E),     # Ctrl+Alt+Del (Security screen)
    (_MOD_CONTROL | _MOD_SHIFT, 0x00),   # IME / layout change sentinel
}


def parse_hotkey(spec: str) -> tuple[int, int] | None:
    parts = [p.strip().upper() for p in str(spec or "").split("+") if p.strip()]
    if not parts:
        return None
    mods = _MOD_NOREPEAT
    vk = None
    for p in parts:
        if p == "ALT":
            mods |= _MOD_ALT
        elif p in ("CTRL", "CONTROL"):
            mods |= _MOD_CONTROL
        elif p == "SHIFT":
            mods |= _MOD_SHIFT
        elif p in ("META", "WIN", "SUPER"):
            mods |= _MOD_WIN
        elif p in _KEY_MAP:
            vk = _KEY_MAP[p]
        elif len(p) == 1 and p.isalnum():
            vk = ord(p)
        elif p.startswith("F") and p[1:].isdigit():
            n = int(p[1:])
            if 1 <= n <= 24:
                vk = 0x6F + n
    if vk is None:
        return None
    return mods, vk


def is_windows_reserved_hotkey(spec: str) -> bool:
    """Return True if a hotkey uses the Windows key or conflicts with native Windows 10/11 bindings."""
    parsed = parse_hotkey(spec)
    if not parsed:
        return True
    mods, vk = parsed
    base_mods = mods & ~_MOD_NOREPEAT
    if base_mods & _MOD_WIN:
        return True  # Never intercept Win+* (Win+., Win+V, Win+Tab, Win+D, Win+L, etc.)
    if base_mods == 0:
        return True  # Require at least one modifier key for global hotkeys
    return (base_mods, vk) in _RESERVED_WINDOWS_COMBOS


class WinHotkeyManager(QAbstractNativeEventFilter):
    """Registers only conflict-free Windows global hotkeys without hooks or DLL injection."""

    def __init__(
        self,
        launcher_bridge: QObject | None = None,
        *,
        on_open: Callable[[], None] | None = None,
        on_emoji: Callable[[int, int], None] | None = None,
        on_tab_step: Callable[[int], None] | None = None,
    ) -> None:
        super().__init__()
        self._bridge = launcher_bridge
        self._on_open = on_open
        self._on_emoji = on_emoji
        self._on_tab_step = on_tab_step
        self._registered: dict[int, str] = {}
        self.failed_hotkeys: list[str] = []

    def register_defaults(self, open_hotkey: str = "Ctrl+Alt+Space", emoji_hotkey: str = "Ctrl+Alt+.") -> None:
        self.unregister_all()
        self.failed_hotkeys = []
        if not IS_WINDOWS:
            return
        user32 = ctypes.windll.user32
        bindings = [
            (101, open_hotkey or "Ctrl+Alt+Space", "open"),
            (102, emoji_hotkey or "Ctrl+Alt+.", "emoji"),
        ]
        for hid, spec, action in bindings:
            if is_windows_reserved_hotkey(spec):
                self.failed_hotkeys.append(f"{spec} (Windows için ayrılmış)")
                continue
            parsed = parse_hotkey(spec)
            if not parsed:
                self.failed_hotkeys.append(f"{spec} (geçersiz)")
                continue
            mods, vk = parsed
            try:
                if user32.RegisterHotKey(None, hid, mods, vk):
                    self._registered[hid] = action
                else:
                    self.failed_hotkeys.append(f"{spec} (başka uygulama tarafından kullanılıyor)")
            except Exception:
                self.failed_hotkeys.append(spec)

    def unregister_all(self) -> None:
        if not IS_WINDOWS:
            self._registered.clear()
            return
        user32 = ctypes.windll.user32
        for hid in list(self._registered):
            try:
                user32.UnregisterHotKey(None, hid)
            except Exception:
                pass
        self._registered.clear()

    def nativeEventFilter(self, eventType, message):
        if not IS_WINDOWS:
            return False, 0
        try:
            if bytes(eventType) in (b"windows_generic_MSG", b"windows_dispatcher_MSG"):
                msg = wintypes.MSG.from_address(int(message))
                if msg.message == _WM_HOTKEY:
                    action = self._registered.get(int(msg.wParam))
                    if action == "open":
                        if self._on_open:
                            self._on_open()
                        elif self._bridge and hasattr(self._bridge, "open"):
                            self._bridge.open()
                        return True, 0
                    if action == "emoji":
                        pt = wintypes.POINT()
                        ctypes.windll.user32.GetCursorPos(ctypes.byref(pt))
                        cx, cy = int(pt.x), int(pt.y)
                        if self._on_emoji:
                            self._on_emoji(cx, cy)
                        elif self._bridge and hasattr(self._bridge, "openEmoji"):
                            self._bridge.openEmoji(cx, cy)
                        return True, 0
        except Exception:
            pass
        return False, 0
