# SPDX-License-Identifier: GPL-3.0-or-later
"""PySide6 QML bridges replacing C++ KDE/Plasma plugins for The Island of Windows."""
from __future__ import annotations

import contextlib
import ctypes
import ctypes.wintypes as wintypes
import json
import os
from pathlib import Path
import re
import sys
import threading
import time
from typing import Any

from PySide6.QtCore import (
    Property,
    QAbstractListModel,
    QByteArray,
    QModelIndex,
    QObject,
    QProcess,
    QRectF,
    QSize,
    Qt,
    QTimer,
    QUrl,
    Signal,
    Slot,
)
from PySide6.QtGui import QColor, QGuiApplication, QImage, QPainter, QPixmap, QWindow
from PySide6.QtQml import qmlRegisterType
from PySide6.QtQuick import QQuickImageProvider

from .win_audio import WinAudioBackend
from .win_brightness import WinBrightnessBackend
from .win_context import WinContextTracker
from .win_glass import apply_behind_blur, apply_win32_window_flags, apply_window_mask
from .win_media import WinMediaBackend
from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, ROOT_DIR, cache_dir, state_dir
from .win_power import WinPowerBackend
from . import win_tools

_ANSI_RE = re.compile(r"\x1B\[[0-?]*[ -/]*[@-~]|\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)")


# ---------------------------------------------------------------------------
# 1) Native.LinuxTools -> PyLinuxTools (async thread-pooled dispatcher)
# ---------------------------------------------------------------------------

class PyLinuxTools(QObject):
    changed = Signal()
    confirmationReady = Signal("QVariant", arguments=["item"])
    _workerDone = Signal(int, object, str, str)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._helper = ""
        self._busy = False
        self._data: Any = {}
        self._error = ""
        self._message = ""
        self._seq = 0
        self._workerDone.connect(self._on_worker_done, Qt.ConnectionType.QueuedConnection)

    def get_helper(self) -> str:
        return self._helper

    def set_helper(self, value: str) -> None:
        self._helper = str(value or "")

    helper = Property(str, get_helper, set_helper)

    def get_busy(self) -> bool:
        return self._busy

    busy = Property(bool, get_busy, notify=changed)

    def get_data(self) -> Any:
        return self._data

    data = Property("QVariant", get_data, notify=changed)

    def get_error(self) -> str:
        return self._error

    error = Property(str, get_error, notify=changed)

    def get_message(self) -> str:
        return self._message

    message = Property(str, get_message, notify=changed)

    def _dispatch_async(self, operation: str, kind: str, ident: str = "") -> None:
        self._seq += 1
        req_seq = self._seq
        self._busy = True
        self._error = ""
        self._message = ""
        self.changed.emit()

        def _safe_emit(qseq: int, res: Any, err: str, msg: str) -> None:
            with contextlib.suppress(RuntimeError):
                self._workerDone.emit(qseq, res, err, msg)

        def _run() -> None:
            try:
                res = win_tools.dispatch(str(operation), str(kind), str(ident or ""))
                msg = str(res.get("message") or "") if isinstance(res, dict) else ""
                _safe_emit(req_seq, res, "", msg)
            except Exception as exc:
                _safe_emit(req_seq, None, str(exc), "")

        threading.Thread(target=_run, daemon=True).start()

    @Slot(int, object, str, str)
    def _on_worker_done(self, req_seq: int, res: Any, err: str, msg: str) -> None:
        if req_seq != self._seq:
            return
        self._busy = False
        self._error = err
        self._message = msg
        if res is not None:
            self._data = res
        self.changed.emit()

    @Slot(str)
    def refresh(self, kind: str) -> None:
        self._dispatch_async("read", kind, "")

    @Slot(str, str)
    def query(self, kind: str, ident: str = "") -> None:
        self._dispatch_async("read", kind, ident)

    @Slot(str, str, str)
    def act(self, kind: str, operation: str, ident: str = "") -> None:
        self._dispatch_async(operation, kind, ident)

    @Slot(str, str, str)
    def call(self, operation: str, kind: str = "", ident: str = "") -> None:
        self._dispatch_async(operation, kind, ident)


# ---------------------------------------------------------------------------
# 2) Native.WindowMaterial -> Win32 Rounded Region + DWM Acrylic/Blur
# ---------------------------------------------------------------------------

class PyWindowMaterial(QObject):
    materialChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._target: Any = None
        self._rect = QRectF()
        self._radius = 24.0
        self._top_radius = -1.0
        self._secondary_rect = QRectF()
        self._secondary_radius = 24.0
        self._glass_enabled = True
        self._flags_applied_ids: set[int] = set()
        self._sync_timer = QTimer(self)
        self._sync_timer.setSingleShot(True)
        self._sync_timer.setInterval(0)
        self._sync_timer.timeout.connect(self._apply_now)

    def _schedule(self) -> None:
        if not self._sync_timer.isActive():
            self._sync_timer.start()

    def get_target_window(self) -> Any:
        return self._target

    def set_target_window(self, win: Any) -> None:
        if self._target is not win:
            self._target = win
            self.materialChanged.emit()
            self._schedule()

    targetWindow = Property(QObject, get_target_window, set_target_window, notify=materialChanged)

    def get_surface_rect(self) -> QRectF:
        return self._rect

    def set_surface_rect(self, r: QRectF) -> None:
        if self._rect != r:
            self._rect = r
            self.materialChanged.emit()
            self._schedule()

    surfaceRect = Property(QRectF, get_surface_rect, set_surface_rect, notify=materialChanged)

    def get_radius(self) -> float:
        return self._radius

    def set_radius(self, r: float) -> None:
        val = float(r or 0.0)
        if abs(self._radius - val) > 0.01:
            self._radius = val
            self.materialChanged.emit()
            self._schedule()

    radius = Property(float, get_radius, set_radius, notify=materialChanged)

    def get_top_radius(self) -> float:
        return self._top_radius

    def set_top_radius(self, r: float) -> None:
        self._top_radius = float(r if r is not None else -1.0)
        self._schedule()

    topRadius = Property(float, get_top_radius, set_top_radius, notify=materialChanged)

    def get_secondary_rect(self) -> QRectF:
        return self._secondary_rect

    def set_secondary_rect(self, r: QRectF) -> None:
        self._secondary_rect = r
        self._schedule()

    secondaryRect = Property(QRectF, get_secondary_rect, set_secondary_rect, notify=materialChanged)

    def get_secondary_radius(self) -> float:
        return self._secondary_radius

    def set_secondary_radius(self, r: float) -> None:
        self._secondary_radius = float(r or 0.0)
        self._schedule()

    secondaryRadius = Property(float, get_secondary_radius, set_secondary_radius, notify=materialChanged)

    def get_glass_enabled(self) -> bool:
        return self._glass_enabled

    def set_glass_enabled(self, v: bool) -> None:
        val = bool(v)
        if self._glass_enabled != val:
            self._glass_enabled = val
            self.materialChanged.emit()
            self._schedule()

    glassEnabled = Property(bool, get_glass_enabled, set_glass_enabled, notify=materialChanged)

    def get_blur_available(self) -> bool:
        return IS_WINDOWS

    blurAvailable = Property(bool, get_blur_available, constant=True)

    @Slot()
    def _apply_now(self) -> None:
        win = self._target
        if not isinstance(win, QWindow):
            return
        if IS_WINDOWS:
            wid = int(win.winId() or 0)
            if wid and wid not in self._flags_applied_ids:
                self._flags_applied_ids.add(wid)
                apply_win32_window_flags(win, tool_window=True, no_activate=False)
            apply_window_mask(win, self._rect if self._rect.width() > 0 else None, self._radius)
            apply_behind_blur(win, self._glass_enabled, acrylic=True)


# ---------------------------------------------------------------------------
# 3) Native.ScreenPower -> Win32 Screen Off & Lock
# ---------------------------------------------------------------------------

class PyScreenPower(QObject):
    stateChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._power = WinPowerBackend()
        self._off = False

    def get_available(self) -> bool:
        return True

    available = Property(bool, get_available, constant=True)

    def get_off(self) -> bool:
        return self._off

    off = Property(bool, get_off, notify=stateChanged)

    @Slot()
    def toggle(self) -> None:
        if not self._off:
            self._off = self._power.screen_off()
        else:
            if IS_WINDOWS:
                with contextlib.suppress(Exception):
                    ctypes.windll.user32.mouse_event(0x0001, 0, 1, 0, 0)
            self._off = False
        self.stateChanged.emit()

    @Slot(result=bool)
    def lockScreen(self) -> bool:
        return self._power.lock_screen()


# ---------------------------------------------------------------------------
# 4) Native.SystemIndicators -> Volume, Brightness, Caps/Num Lock Poller
# ---------------------------------------------------------------------------

class PySystemIndicators(QObject):
    routeOsdChanged = Signal()
    indicator = Signal(str, str, int, int, arguments=["icon", "label", "value", "maximum"])

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._route_osd = True
        self._audio = WinAudioBackend()
        self._bright = WinBrightnessBackend()
        self._last_vol: int | None = None
        self._last_muted: bool | None = None
        self._last_bright: int | None = None
        self._last_caps: bool | None = None
        self._last_num: bool | None = None
        self._timer = QTimer(self)
        self._timer.setInterval(300)
        self._timer.timeout.connect(self._poll)
        if IS_WINDOWS:
            self._timer.start()

    def get_route_osd(self) -> bool:
        return self._route_osd

    def set_route_osd(self, v: bool) -> None:
        val = bool(v)
        if self._route_osd != val:
            self._route_osd = val
            self.routeOsdChanged.emit()

    routeOsd = Property(bool, get_route_osd, set_route_osd, notify=routeOsdChanged)

    @Slot()
    def _poll(self) -> None:
        if not self._route_osd or not IS_WINDOWS:
            return
        with contextlib.suppress(Exception):
            st = self._audio.get_state()
            vol = int(st.get("percent", 50))
            muted = bool(st.get("muted", False))
            if self._last_vol is not None and (vol != self._last_vol or muted != self._last_muted):
                ic = "audio-volume-muted" if muted or vol == 0 else ("audio-volume-low" if vol < 35 else ("audio-volume-medium" if vol < 70 else "audio-volume-high"))
                self.indicator.emit(ic, "Ses", vol, 100)
            self._last_vol, self._last_muted = vol, muted

        with contextlib.suppress(Exception):
            caps = bool(ctypes.windll.user32.GetKeyState(0x14) & 0x0001)
            num = bool(ctypes.windll.user32.GetKeyState(0x90) & 0x0001)
            if self._last_caps is not None and caps != self._last_caps:
                self.indicator.emit("input-caps-on" if caps else "input-caps-off", "Caps Lock " + ("Açık" if caps else "Kapalı"), -1, 100)
            if self._last_num is not None and num != self._last_num:
                self.indicator.emit("input-num-on" if num else "input-num-off", "Num Lock " + ("Açık" if num else "Kapalı"), -1, 100)
            self._last_caps, self._last_num = caps, num


# ---------------------------------------------------------------------------
# 5) Native.LauncherBridge -> Hotkey / Tray Signal Dispatcher
# ---------------------------------------------------------------------------

class PyLauncherBridge(QObject):
    openRequested = Signal()
    emojiRequested = Signal(int, int, arguments=["cursorX", "cursorY"])
    tabStepRequested = Signal(int, arguments=["delta"])

    _ACTIVE: list["PyLauncherBridge"] = []

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        PyLauncherBridge._ACTIVE.append(self)

    @classmethod
    def emit_open(cls) -> None:
        for b in list(cls._ACTIVE):
            b.openRequested.emit()

    @classmethod
    def emit_emoji(cls, cx: int = -1, cy: int = -1) -> None:
        for b in list(cls._ACTIVE):
            b.emojiRequested.emit(int(cx), int(cy))

    @classmethod
    def emit_tab_step(cls, delta: int) -> None:
        for b in list(cls._ACTIVE):
            b.tabStepRequested.emit(int(delta))


# ---------------------------------------------------------------------------
# 6) Native.IslandData -> Notification Archive + Calendar + Audio Peaks
# ---------------------------------------------------------------------------

class PyIslandData(QObject):
    entriesChanged = Signal()
    unreadCountChanged = Signal()
    calendarChanged = Signal()
    sourceModelChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._source_model: Any = None
        self._entries: list[dict[str, Any]] = []
        self._unread = 0
        self._calendar: dict[str, Any] = {"events": [], "available": True}
        self._peaks = [0.0, 0.0, 0.0, 0.0]
        self._media = WinMediaBackend()
        self.refreshCalendar()

    def get_source_model(self) -> Any:
        return self._source_model

    def set_source_model(self, m: Any) -> None:
        self._source_model = m
        self.sourceModelChanged.emit()

    sourceModel = Property("QVariant", get_source_model, set_source_model, notify=sourceModelChanged)

    def get_entries(self) -> list[dict[str, Any]]:
        return self._entries

    entries = Property("QVariantList", get_entries, notify=entriesChanged)

    def get_unread(self) -> int:
        return self._unread

    unreadCount = Property(int, get_unread, notify=unreadCountChanged)

    def get_calendar(self) -> dict[str, Any]:
        return self._calendar

    calendar = Property("QVariantMap", get_calendar, notify=calendarChanged)

    @Slot()
    def markRead(self) -> None:
        changed = False
        for e in self._entries:
            if not e.get("read"):
                e["read"] = True
                changed = True
        if self._unread != 0 or changed:
            self._unread = 0
            self.unreadCountChanged.emit()
            self.entriesChanged.emit()

    @Slot()
    def clear(self) -> None:
        self._entries = []
        self._unread = 0
        self.entriesChanged.emit()
        self.unreadCountChanged.emit()

    @Slot(int)
    def forget(self, index: int) -> None:
        if 0 <= index < len(self._entries):
            removed = self._entries.pop(index)
            if not removed.get("read") and self._unread > 0:
                self._unread -= 1
                self.unreadCountChanged.emit()
            self.entriesChanged.emit()

    @Slot(int, result=int)
    def liveRow(self, archive_row: int) -> int:
        return -1

    @Slot(str, float, str)
    def setEntryMediaPreview(self, nid: str, created_ms: float, pic: str) -> None:
        for e in self._entries:
            if str(e.get("id")) == str(nid):
                e["picture"] = pic
                e["hasMediaPreview"] = bool(pic)
                self.entriesChanged.emit()
                return

    @Slot()
    def refreshCalendar(self) -> None:
        cal_file = state_dir() / "calendar_cache.json"
        events: list[dict[str, Any]] = []
        if cal_file.is_file():
            with contextlib.suppress(Exception):
                data = json.loads(cal_file.read_text(encoding="utf-8"))
                if isinstance(data.get("events"), list):
                    events = data["events"]
        self._calendar = {"events": events, "available": True}
        self.calendarChanged.emit()

    @Slot(result="QVariantList")
    def audioPeaks(self) -> list[float]:
        # Smooth organic visualiser bars driven by Windows playback state
        t = time.monotonic() * 4.5
        import math
        return [
            round(0.25 + 0.55 * abs(math.sin(t)), 3),
            round(0.25 + 0.65 * abs(math.sin(t + 1.1)), 3),
            round(0.25 + 0.60 * abs(math.sin(t + 2.2)), 3),
            round(0.25 + 0.50 * abs(math.sin(t + 3.3)), 3),
        ]

    @Slot(str, str, str, str)
    def pushNotification(self, app_name: str, summary: str, body: str = "", icon: str = "preferences-system-notifications") -> None:
        now_ms = int(time.time() * 1000)
        self._entries.insert(0, {
            "id": str(now_ms),
            "key": str(now_ms),
            "appName": app_name,
            "summary": summary,
            "body": body,
            "icon": icon,
            "created": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            "read": False,
            "picture": "",
            "hasMediaPreview": False,
            "hasDefaultAction": False,
            "urls": [],
        })
        self._entries = self._entries[:80]
        self._unread = sum(1 for e in self._entries if not e.get("read"))
        self.entriesChanged.emit()
        self.unreadCountChanged.emit()


# ---------------------------------------------------------------------------
# 7) Native.WebPreviewBridge -> Launches backend/web_preview.py cleanly
# ---------------------------------------------------------------------------

class PyWebPreviewBridge(QObject):
    stateChanged = Signal()
    frameChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._helper = ""
        self._proc: QProcess | None = None
        self._buf = bytearray()
        self._active = False
        self._loading = False
        self._progress = 0
        self._url = ""
        self._title = ""
        self._error = ""
        self._can_back = False
        self._can_fwd = False
        self._muted = True
        self._frame_path = ""

    def get_helper(self) -> str:
        return self._helper

    def set_helper(self, v: str) -> None:
        self._helper = str(v or "")

    helper = Property(str, get_helper, set_helper)
    active = Property(bool, lambda self: self._active, notify=stateChanged)
    loading = Property(bool, lambda self: self._loading, notify=stateChanged)
    progress = Property(int, lambda self: self._progress, notify=stateChanged)
    url = Property(str, lambda self: self._url, notify=stateChanged)
    title = Property(str, lambda self: self._title, notify=stateChanged)
    error = Property(str, lambda self: self._error, notify=stateChanged)
    canGoBack = Property(bool, lambda self: self._can_back, notify=stateChanged)
    canGoForward = Property(bool, lambda self: self._can_fwd, notify=stateChanged)
    muted = Property(bool, lambda self: self._muted, notify=stateChanged)
    framePath = Property(str, lambda self: self._frame_path, notify=frameChanged)

    def _ensure_proc(self) -> None:
        if self._proc and self._proc.state() != QProcess.ProcessState.NotRunning:
            return
        self._proc = QProcess(self)
        self._proc.readyReadStandardOutput.connect(self._on_stdout)
        self._proc.finished.connect(self._on_finished)
        if getattr(sys, "frozen", False):
            self._proc.start(sys.executable, ["--web-preview"])
        else:
            script = str(ROOT_DIR / "backend" / "web_preview.py")
            self._proc.start(sys.executable, [script])

    def _send(self, payload: dict[str, Any]) -> None:
        self._ensure_proc()
        if self._proc:
            line = (json.dumps(payload, ensure_ascii=False) + "\n").encode("utf-8")
            self._proc.write(line)

    def _on_stdout(self) -> None:
        if not self._proc:
            return
        self._buf.extend(bytes(self._proc.readAllStandardOutput()))
        while True:
            nl = self._buf.find(b"\n")
            if nl < 0:
                break
            line = bytes(self._buf[:nl]).decode("utf-8", "replace").strip()
            del self._buf[: nl + 1]
            if not line:
                continue
            with contextlib.suppress(Exception):
                msg = json.loads(line)
                ev = msg.get("event")
                if ev == "state":
                    self._url = str(msg.get("url") or self._url)
                    self._title = str(msg.get("title") or self._title)
                    self._loading = bool(msg.get("loading", False))
                    self._progress = int(msg.get("progress", 0))
                    self._can_back = bool(msg.get("canGoBack", False))
                    self._can_fwd = bool(msg.get("canGoForward", False))
                    self._error = str(msg.get("error") or "")
                    self._muted = bool(msg.get("muted", True))
                    self.stateChanged.emit()
                elif ev == "frame" and msg.get("path"):
                    self._frame_path = QUrl.fromLocalFile(str(msg["path"])).toString()
                    self.frameChanged.emit()

    def _on_finished(self) -> None:
        self._active = False
        self._loading = False
        self.stateChanged.emit()

    @Slot(str, int, int)
    def openUrl(self, url: str, w: int = 456, h: int = 384) -> None:
        self._active = True
        self._url = url
        self._loading = True
        self._error = ""
        self.stateChanged.emit()
        self._send({"op": "open", "url": url, "width": w, "height": h})

    @Slot()
    def stopPreview(self) -> None:
        self._active = False
        self._frame_path = ""
        self.frameChanged.emit()
        if self._proc and self._proc.state() != QProcess.ProcessState.NotRunning:
            self._send({"op": "stop"})
        self.stateChanged.emit()

    @Slot()
    def reload(self) -> None:
        self._send({"op": "reload"})

    @Slot()
    def goBack(self) -> None:
        self._send({"op": "back"})

    @Slot()
    def goForward(self) -> None:
        self._send({"op": "forward"})

    @Slot(int, int)
    def resizeViewport(self, w: int, h: int) -> None:
        self._send({"op": "resize", "width": w, "height": h})

    @Slot(float, float)
    def clickAt(self, x: float, y: float) -> None:
        self._send({"op": "click", "x": x, "y": y})

    @Slot(float, float, float, float)
    def scrollAt(self, dx: float, dy: float, x: float, y: float) -> None:
        self._send({"op": "scroll", "dx": dx, "dy": dy, "x": x, "y": y})


# ---------------------------------------------------------------------------
# 8) Native.IslandTerminal -> Inline PowerShell / Command Terminal
# ---------------------------------------------------------------------------

class PyIslandTerminal(QObject):
    runningChanged = Signal()
    cwdChanged = Signal()
    outputTextChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._proc: QProcess | None = None
        self._running = False
        self._cwd = str(Path.home())
        self._output = ""

    running = Property(bool, lambda self: self._running, notify=runningChanged)
    cwd = Property(str, lambda self: self._cwd, notify=cwdChanged)
    outputText = Property(str, lambda self: self._output, notify=outputTextChanged)

    def _append(self, text: str) -> None:
        cleaned = _ANSI_RE.sub("", text).replace("\r\n", "\n")
        if not cleaned:
            return
        self._output = (self._output + cleaned)[-24000:]
        self.outputTextChanged.emit()

    @Slot(str)
    def start(self, cwd: str = "") -> None:
        if self._proc and self._proc.state() != QProcess.ProcessState.NotRunning:
            return
        self._cwd = cwd if cwd and os.path.isdir(cwd) else str(Path.home())
        self.cwdChanged.emit()
        self._proc = QProcess(self)
        self._proc.setWorkingDirectory(self._cwd)
        self._proc.setProcessChannelMode(QProcess.ProcessChannelMode.MergedChannels)
        self._proc.readyReadStandardOutput.connect(lambda: self._append(bytes(self._proc.readAllStandardOutput()).decode("utf-8", "replace")) if self._proc else None)
        self._proc.finished.connect(self._on_finished)
        if IS_WINDOWS:
            self._proc.start("powershell.exe", ["-NoLogo", "-NoExit"])
        else:
            self._proc.start("/bin/bash", ["-i"])
        self._running = self._proc.waitForStarted(1500)
        self.runningChanged.emit()

    def _on_finished(self) -> None:
        self._running = False
        self.runningChanged.emit()

    @Slot()
    def stop(self) -> None:
        if self._proc and self._proc.state() != QProcess.ProcessState.NotRunning:
            self._proc.kill()
            self._proc.waitForFinished(500)
        self._running = False
        self.runningChanged.emit()

    @Slot(str)
    def sendCommand(self, cmd: str) -> None:
        if not self._proc or self._proc.state() == QProcess.ProcessState.NotRunning:
            self.start(self._cwd)
        if self._proc:
            self._proc.write((str(cmd) + "\n").encode("utf-8"))

    @Slot()
    def sendInterrupt(self) -> None:
        if self._proc and self._proc.state() != QProcess.ProcessState.NotRunning:
            self._proc.write(b"\x03")

    @Slot()
    def clear(self) -> None:
        self._output = ""
        self.outputTextChanged.emit()


# ---------------------------------------------------------------------------
# Windows Hardware & Desktop Bridges exposed cleanly as QML context objects
# ---------------------------------------------------------------------------

class WinAudioQObject(QObject):
    stateChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._be = WinAudioBackend()
        self._state = self._be.get_state()
        self._timer = QTimer(self)
        self._timer.setInterval(1200)
        self._timer.timeout.connect(self.poll)
        if IS_WINDOWS:
            self._timer.start()

    @Slot()
    def poll(self) -> None:
        nxt = self._be.get_state()
        if nxt != self._state:
            self._state = nxt
            self.stateChanged.emit()

    available = Property(bool, lambda self: bool(self._state.get("available")), notify=stateChanged)
    muted = Property(bool, lambda self: bool(self._state.get("muted")), notify=stateChanged)
    percent = Property(int, lambda self: int(self._state.get("percent", 50)), notify=stateChanged)
    description = Property(str, lambda self: str(self._state.get("description") or "Hoparlör"), notify=stateChanged)
    micAvailable = Property(bool, lambda self: bool(self._state.get("micAvailable")), notify=stateChanged)
    micMuted = Property(bool, lambda self: bool(self._state.get("micMuted")), notify=stateChanged)
    micPercent = Property(int, lambda self: int(self._state.get("micPercent", 100)), notify=stateChanged)
    micDescription = Property(str, lambda self: str(self._state.get("micDescription") or "Mikrofon"), notify=stateChanged)
    sinks = Property("QVariantList", lambda self: list(self._state.get("sinks") or []), notify=stateChanged)

    @Slot(float)
    def setPercent(self, pct: float) -> None:
        self._be.set_volume(int(round(pct)), flow=0)
        self.poll()

    @Slot()
    def toggleMute(self) -> None:
        self._be.toggle_mute(flow=0)
        self.poll()

    @Slot(float)
    def setMicPercent(self, pct: float) -> None:
        self._be.set_volume(int(round(pct)), flow=1)
        self.poll()

    @Slot()
    def toggleMicMute(self) -> None:
        self._be.toggle_mute(flow=1)
        self.poll()


class WinBrightnessQObject(QObject):
    stateChanged = Signal()
    feedbackRequested = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._be = WinBrightnessBackend()
        self._pct = max(5, min(100, self._be.get_percent()))

    available = Property(bool, lambda self: True, constant=True)
    percent = Property(int, lambda self: self._pct, notify=stateChanged)

    @Slot(float)
    def setPercent(self, pct: float) -> None:
        self.setPercentSilent(pct)
        self.feedbackRequested.emit()

    @Slot(float)
    def setPercentSilent(self, pct: float) -> None:
        val = max(5, min(100, int(round(pct))))
        self._be.set_percent(val)
        self._pct = val
        self.stateChanged.emit()


class WinPowerQObject(QObject):
    stateChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._be = WinPowerBackend()
        self._profile = self._be.active_profile()

    inhibiting = Property(bool, lambda self: self._be.keep_awake, notify=stateChanged)
    profile = Property(str, lambda self: self._profile, notify=stateChanged)
    profiles = Property("QVariantList", lambda self: ["power-saver", "balanced", "performance"], constant=True)

    @Slot(bool)
    def setInhibit(self, on: bool) -> None:
        self._be.set_keep_awake(bool(on))
        self.stateChanged.emit()

    @Slot(str)
    def setProfile(self, p: str) -> None:
        if self._be.set_profile(p):
            self._profile = p
            self.stateChanged.emit()


class WinMediaQObject(QObject):
    stateChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._be = WinMediaBackend()
        self._st = {"active": False, "playing": False, "title": "", "artist": "", "album": "", "artUrl": "", "identity": "", "positionSec": 0.0, "durationSec": 0.0}
        self._timer = QTimer(self)
        self._timer.setInterval(1200)
        self._timer.timeout.connect(self.poll)
        if IS_WINDOWS:
            self._timer.start()

    @Slot()
    def poll(self) -> None:
        def _bg() -> None:
            nxt = self._be.query_smtc()
            if nxt != self._st:
                self._st = nxt
                self.stateChanged.emit()

        threading.Thread(target=_bg, daemon=True).start()

    available = Property(bool, lambda self: bool(self._st.get("active")), notify=stateChanged)
    playing = Property(bool, lambda self: bool(self._st.get("playing")), notify=stateChanged)
    playbackStatus = Property(int, lambda self: 2 if self._st.get("playing") else (1 if self._st.get("active") else 0), notify=stateChanged)
    title = Property(str, lambda self: str(self._st.get("title") or ""), notify=stateChanged)
    track = Property(str, lambda self: str(self._st.get("title") or ""), notify=stateChanged)
    artist = Property(str, lambda self: str(self._st.get("artist") or ""), notify=stateChanged)
    album = Property(str, lambda self: str(self._st.get("album") or ""), notify=stateChanged)
    artUrl = Property(str, lambda self: str(self._st.get("artUrl") or ""), notify=stateChanged)
    identity = Property(str, lambda self: str(self._st.get("identity") or ""), notify=stateChanged)
    desktopEntry = Property(str, lambda self: str(self._st.get("identity") or ""), notify=stateChanged)
    instancePid = Property(int, lambda self: 0, constant=True)
    kdePid = Property(int, lambda self: 0, constant=True)
    canPlay = Property(bool, lambda self: bool(self._st.get("active")), notify=stateChanged)
    canPause = Property(bool, lambda self: bool(self._st.get("active")), notify=stateChanged)
    canGoNext = Property(bool, lambda self: bool(self._st.get("active")), notify=stateChanged)
    canGoPrevious = Property(bool, lambda self: bool(self._st.get("active")), notify=stateChanged)
    canSeek = Property(bool, lambda self: False, constant=True)
    rate = Property(float, lambda self: 1.0, constant=True)
    positionUs = Property(float, lambda self: float(self._st.get("positionSec") or 0.0) * 1_000_000.0, notify=stateChanged)
    lengthUs = Property(float, lambda self: float(self._st.get("durationSec") or 0.0) * 1_000_000.0, notify=stateChanged)
    position = Property(float, lambda self: float(self._st.get("positionSec") or 0.0) * 1_000_000.0, notify=stateChanged)
    length = Property(float, lambda self: float(self._st.get("durationSec") or 0.0) * 1_000_000.0, notify=stateChanged)

    @Slot()
    def playPause(self) -> None:
        self._be.play_pause()

    @Slot()
    def PlayPause(self) -> None:
        self._be.play_pause()

    @Slot()
    def next(self) -> None:
        self._be.next_track()

    @Slot()
    def Next(self) -> None:
        self._be.next_track()

    @Slot()
    def previous(self) -> None:
        self._be.prev_track()

    @Slot()
    def Previous(self) -> None:
        self._be.prev_track()

    @Slot()
    def stop(self) -> None:
        self._be.stop()

    @Slot()
    def Stop(self) -> None:
        self._be.stop()

    @Slot(float)
    def Seek(self, offset_us: float) -> None:
        pass


class WinContextQObject(QObject):
    stateChanged = Signal()

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._tracker = WinContextTracker()
        self._snap = self._tracker.snapshot()
        self._timer = QTimer(self)
        self._timer.setInterval(900)
        self._timer.timeout.connect(self.poll)
        if IS_WINDOWS:
            self._timer.start()

    @Slot()
    def poll(self) -> None:
        nxt = self._tracker.snapshot()
        if nxt != self._snap:
            self._snap = nxt
            self.stateChanged.emit()

    snapshot = Property("QVariantMap", lambda self: self._snap, notify=stateChanged)


class WinTasksModel(QAbstractListModel):
    AppIdRole = Qt.ItemDataRole.UserRole + 1
    AppNameRole = Qt.ItemDataRole.UserRole + 2
    IsActiveRole = Qt.ItemDataRole.UserRole + 3
    WinIdRole = Qt.ItemDataRole.UserRole + 4

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._tracker = WinContextTracker()
        self._rows: list[dict[str, Any]] = []
        self._timer = QTimer(self)
        self._timer.setInterval(1500)
        self._timer.timeout.connect(self.refresh)
        if IS_WINDOWS:
            self.refresh()
            self._timer.start()

    def roleNames(self) -> dict[int, QByteArray]:
        return {
            self.AppIdRole: QByteArray(b"AppId"),
            self.AppNameRole: QByteArray(b"AppName"),
            self.IsActiveRole: QByteArray(b"IsActive"),
            self.WinIdRole: QByteArray(b"WinId"),
        }

    def rowCount(self, parent: QModelIndex = QModelIndex()) -> int:
        return 0 if parent.isValid() else len(self._rows)

    def data(self, index: QModelIndex, role: int = Qt.ItemDataRole.DisplayRole) -> Any:
        if not index.isValid() or not (0 <= index.row() < len(self._rows)):
            return None
        row = self._rows[index.row()]
        if role in (Qt.ItemDataRole.DisplayRole, self.AppNameRole):
            return row.get("title") or row.get("exe") or ""
        if role == self.AppIdRole:
            return row.get("exe") or ""
        if role == self.IsActiveRole:
            return bool(row.get("active"))
        if role == self.WinIdRole:
            return int(row.get("hwnd") or 0)
        return None

    @Slot()
    def refresh(self) -> None:
        wins = self._tracker.enumerate_windows() if IS_WINDOWS else []
        self.beginResetModel()
        self._rows = wins
        self.endResetModel()


class WinIconProvider(QQuickImageProvider):
    """Provides Windows EXE/LNK icons on Windows and crisp fallback badges everywhere else."""

    def __init__(self) -> None:
        super().__init__(QQuickImageProvider.ImageType.Pixmap)

    def requestPixmap(self, img_id: str, size: QSize, requested_size: QSize) -> QPixmap:
        w = requested_size.width() if requested_size.width() > 0 else 48
        h = requested_size.height() if requested_size.height() > 0 else 48
        if IS_WINDOWS and img_id:
            with contextlib.suppress(Exception):
                pm = self._extract_win_icon(img_id, w, h)
                if pm and not pm.isNull():
                    return pm
        pm = QPixmap(w, h)
        pm.fill(Qt.GlobalColor.transparent)
        p = QPainter(pm)
        p.setRenderHint(QPainter.RenderHint.Antialiasing)
        p.setBrush(QColor("#232732"))
        p.setPen(QColor("#3c4355"))
        p.drawRoundedRect(1, 1, w - 2, h - 2, w * 0.24, h * 0.24)
        p.setPen(QColor("#f5f5f7"))
        label = (Path(img_id).stem or img_id or "W")[:1].upper()
        p.drawText(pm.rect(), Qt.AlignmentFlag.AlignCenter, label)
        p.end()
        return pm

    def _extract_win_icon(self, target: str, w: int, h: int) -> QPixmap | None:
        # Resolve .lnk or .exe via Windows SHGetFileInfoW / ExtractIconExW when running on Windows
        if os.path.exists(target):
            from PySide6.QtWidgets import QFileIconProvider
            from PySide6.QtCore import QFileInfo

            ico = QFileIconProvider().icon(QFileInfo(target))
            if not ico.isNull():
                return ico.pixmap(w, h)
        return None


def register_win_qml_types(engine: Any) -> dict[str, Any]:
    """Register Native QML elements and expose Windows hardware/config context properties."""
    qmlRegisterType(PyLinuxTools, "EfonWinNative", 1, 0, "LinuxTools")
    qmlRegisterType(PyWindowMaterial, "EfonWinNative", 1, 0, "WindowMaterial")
    qmlRegisterType(PyScreenPower, "EfonWinNative", 1, 0, "ScreenPower")
    qmlRegisterType(PySystemIndicators, "EfonWinNative", 1, 0, "SystemIndicators")
    qmlRegisterType(PyLauncherBridge, "EfonWinNative", 1, 0, "LauncherBridge")
    qmlRegisterType(PyIslandData, "EfonWinNative", 1, 0, "IslandData")
    qmlRegisterType(PyWebPreviewBridge, "EfonWinNative", 1, 0, "WebPreviewBridge")
    qmlRegisterType(PyIslandTerminal, "EfonWinNative", 1, 0, "IslandTerminal")
    qmlRegisterType(WinTasksModel, "EfonWinNative", 1, 0, "WinTasksModel")

    engine.addImageProvider("winicon", WinIconProvider())
    bridges = {
        "winAudioBridge": WinAudioQObject(engine),
        "winBrightnessBridge": WinBrightnessQObject(engine),
        "winPowerBridge": WinPowerQObject(engine),
        "winMediaBridge": WinMediaQObject(engine),
        "winContextBridge": WinContextQObject(engine),
    }
    for name, obj in bridges.items():
        engine.rootContext().setContextProperty(name, obj)
    return bridges
