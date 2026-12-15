#!/usr/bin/env python3
"""Offscreen QtWebEngine preview helper for inline notification link previews."""
from __future__ import annotations

import html
import json
import os
import queue
import signal
import sys
import tempfile
import threading
import urllib.parse
from pathlib import Path

if str(Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from backend.win_paths import IS_WINDOWS, cache_dir

os.environ.setdefault('QT_QPA_PLATFORM', 'offscreen')
os.environ.setdefault(
    'QTWEBENGINE_CHROMIUM_FLAGS',
    '--no-sandbox --disable-gpu --disable-gpu-compositing --autoplay-policy=user-gesture-required',
)
os.environ.pop('QT_SCALE_FACTOR', None)

from PySide6.QtCore import (  # noqa: E402
    QEvent,
    QPoint,
    QPointF,
    Qt,
    QTimer,
    QUrl,
)
from PySide6.QtGui import QColor, QMouseEvent, QWheelEvent  # noqa: E402
from PySide6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineSettings  # noqa: E402
from PySide6.QtWebEngineWidgets import QWebEngineView  # noqa: E402
from PySide6.QtWidgets import QApplication  # noqa: E402


ALLOWED_SCHEMES = {'http', 'https'}


def validate_web_url(raw: str) -> str | None:
    text = str(raw or '').strip()
    if not text:
        return None
    try:
        parsed = urllib.parse.urlsplit(text)
    except ValueError:
        return None
    if parsed.scheme.lower() not in ALLOWED_SCHEMES or not parsed.netloc:
        return None
    return text


def runtime_preview_dir() -> Path:
    out = cache_dir() / 'web-preview'
    out.mkdir(parents=True, exist_ok=True)
    return out


class InterceptPage(QWebEnginePage):
    """Redirect target=_blank popups back into the single inline preview page."""

    def __init__(self, profile: QWebEngineProfile, preview_ctrl: 'WebPreviewController'):
        super().__init__(profile, preview_ctrl.view)
        self._ctrl = preview_ctrl

    def acceptNavigationRequest(self, url: QUrl, nav_type: QWebEnginePage.NavigationType, is_main_frame: bool) -> bool:
        target = validate_web_url(url.toString())
        if target:
            self._ctrl.open_url(target)
        QTimer.singleShot(0, self.deleteLater)
        return False


class PreviewPage(QWebEnginePage):
    """Restricted single-tab page for interactive inline notification previews."""

    def __init__(self, profile: QWebEngineProfile, preview_ctrl: 'WebPreviewController'):
        super().__init__(profile, preview_ctrl.view)
        self._ctrl = preview_ctrl

    def acceptNavigationRequest(self, url: QUrl, nav_type: QWebEnginePage.NavigationType, is_main_frame: bool) -> bool:
        if not is_main_frame:
            return True
        scheme = url.scheme().lower()
        if scheme in ('http', 'https', 'about'):
            return True
        if scheme == 'data' and self._ctrl.allow_internal_data:
            return True
        return False

    def createWindow(self, _window_type: QWebEnginePage.WebWindowType) -> QWebEnginePage:
        return InterceptPage(self.profile(), self._ctrl)


class WebPreviewController:
    """Manages an offscreen QWebEngineView controlled by line-delimited JSON on stdin."""

    def __init__(self, app: QApplication):
        self.app = app
        self.out_dir = runtime_preview_dir()
        self.seq = 0
        self.width = 456
        self.height = 384
        self.loading = False
        self.progress = 0
        self.last_error = ''
        self.requested_url = ''
        self.allow_internal_data = False
        self._buf = bytearray()

        # Clean stale frame artifacts from previous sessions on startup.
        for old in self.out_dir.glob('frame_*.png'):
            try:
                old.unlink()
            except OSError:
                pass

        self.profile = QWebEngineProfile()
        self.profile.setHttpCacheType(QWebEngineProfile.MemoryHttpCache)
        self.profile.setPersistentCookiesPolicy(QWebEngineProfile.NoPersistentCookies)
        self.profile.downloadRequested.connect(lambda item: item.cancel())

        self.view = QWebEngineView()
        self.view.setAttribute(Qt.WA_DontShowOnScreen, True)
        self.page = PreviewPage(self.profile, self)
        self.view.setPage(self.page)
        self.page.setBackgroundColor(QColor('#111318'))
        self.page.setAudioMuted(True)

        settings = self.page.settings()
        settings.setAttribute(QWebEngineSettings.PluginsEnabled, False)
        settings.setAttribute(QWebEngineSettings.JavascriptCanOpenWindows, False)
        settings.setAttribute(QWebEngineSettings.LocalContentCanAccessRemoteUrls, False)
        settings.setAttribute(QWebEngineSettings.LocalContentCanAccessFileUrls, False)
        settings.setAttribute(QWebEngineSettings.FocusOnNavigationEnabled, False)

        self.view.setZoomFactor(0.88)
        self.view.resize(self.width, self.height)
        self.view.show()

        self.grab_timer = QTimer()
        self.grab_timer.setSingleShot(True)
        self.grab_timer.setInterval(45)
        self.grab_timer.timeout.connect(self._grab_now)

        self.pulse_timer = QTimer()
        self.pulse_timer.setInterval(180)
        self.pulse_timer.timeout.connect(self.schedule_grab)

        self.page.loadStarted.connect(self._on_load_started)
        self.page.loadProgress.connect(self._on_load_progress)
        self.page.loadFinished.connect(self._on_load_finished)
        self.page.titleChanged.connect(lambda _t: self._emit_meta())
        self.page.urlChanged.connect(lambda _u: self._emit_meta())

        self._cmd_q: queue.Queue[dict | None] = queue.Queue()

        def _stdin_worker() -> None:
            while True:
                try:
                    line = sys.stdin.readline()
                except OSError:
                    self._cmd_q.put(None)
                    return
                if not line:
                    self._cmd_q.put(None)
                    return
                line = line.strip()
                if not line:
                    continue
                try:
                    cmd = json.loads(line)
                    if isinstance(cmd, dict):
                        self._cmd_q.put(cmd)
                except json.JSONDecodeError:
                    continue

        threading.Thread(target=_stdin_worker, daemon=True).start()
        self.stdin_timer = QTimer()
        self.stdin_timer.setInterval(15)
        self.stdin_timer.timeout.connect(self._pump_stdin)
        self.stdin_timer.start()

    def _emit(self, payload: dict) -> None:
        try:
            sys.stdout.write(json.dumps(payload, ensure_ascii=False) + '\n')
            sys.stdout.flush()
        except OSError:
            self.app.quit()

    def _current_meta(self) -> dict:
        cur_url = self.page.url().toString()
        if cur_url.startswith('data:'):
            cur_url = self.requested_url
        history = self.page.history()
        return {
            'url': cur_url or self.requested_url,
            'title': str(self.page.title() or ''),
            'loading': bool(self.loading),
            'progress': int(self.progress),
            'canGoBack': bool(history.canGoBack()),
            'canGoForward': bool(history.canGoForward()),
            'error': str(self.last_error or ''),
            'muted': bool(self.page.isAudioMuted()),
        }

    def _emit_meta(self) -> None:
        self._emit({'event': 'state', **self._current_meta()})

    def _on_load_started(self) -> None:
        self.loading = True
        self.progress = 5
        self.last_error = ''
        self.pulse_timer.start()
        self._emit_meta()

    def _on_load_progress(self, value: int) -> None:
        self.progress = max(0, min(100, int(value)))
        self._emit_meta()
        if value >= 40 and not self.grab_timer.isActive():
            self.schedule_grab(80)

    def _on_load_finished(self, ok: bool) -> None:
        self.loading = False
        self.progress = 100
        self.pulse_timer.stop()
        if not ok:
            cur = self.page.url().toString()
            if not cur.startswith('data:'):
                self.last_error = 'Sayfa yüklenemedi veya bağlantı engellendi.'
                self._show_error_page(self.requested_url or cur, self.last_error)
        self.schedule_grab(20)
        QTimer.singleShot(260, lambda: self.schedule_grab(0))

    def _show_error_page(self, url: str, msg: str) -> None:
        self.allow_internal_data = True
        doc = (
            "<html><body style='background:#111318;color:#e5e7eb;font-family:sans-serif;"
            "display:flex;align-items:center;justify-content:center;height:100vh;margin:0;padding:24px;text-align:center'>"
            f"<div><div style='font-size:15px;font-weight:600;margin-bottom:8px'>{html.escape(msg)}</div>"
            f"<div style='font-size:12px;color:#9ca3af;word-break:break-all'>{html.escape(url)}</div>"
            "</div></body></html>"
        )
        self.page.setHtml(doc, QUrl('https://preview.invalid/'))
        QTimer.singleShot(50, lambda: setattr(self, 'allow_internal_data', False))

    def schedule_grab(self, delay_ms: int = 45) -> None:
        if delay_ms <= 0:
            if not self.grab_timer.isActive():
                self._grab_now()
            return
        if not self.grab_timer.isActive() or delay_ms < self.grab_timer.remainingTime():
            self.grab_timer.start(delay_ms)

    def _grab_now(self) -> None:
        pixmap = self.view.grab()
        if pixmap.isNull():
            return
        self.seq += 1
        out_path = self.out_dir / f'frame_{self.seq}.png'
        fd, tmp_name = tempfile.mkstemp(prefix='.frame-', suffix='.png', dir=self.out_dir)
        os.close(fd)
        try:
            saved = pixmap.save(tmp_name, 'PNG')
            if not saved:
                os.unlink(tmp_name)
                return
            os.replace(tmp_name, out_path)
        except OSError:
            try:
                if os.path.exists(tmp_name):
                    os.unlink(tmp_name)
            except OSError:
                pass
            return

        # Keep last 4 frames so QML Image transitions cleanly without losing the previous frame.
        old_cutoff = self.seq - 4
        if old_cutoff > 0:
            for candidate in self.out_dir.glob('frame_*.png'):
                try:
                    num = int(candidate.stem.split('_', 1)[1])
                except (ValueError, IndexError):
                    continue
                if num <= old_cutoff:
                    try:
                        candidate.unlink()
                    except OSError:
                        pass

        self._emit({
            'event': 'frame',
            'seq': self.seq,
            'path': out_path.as_uri(),
            **self._current_meta(),
        })

    def open_url(self, url: str) -> None:
        valid = validate_web_url(url)
        if not valid:
            self.last_error = 'Geçersiz veya desteklenmeyen bağlantı.'
            self._emit_meta()
            return
        self.requested_url = valid
        self.last_error = ''
        self.view.load(QUrl(valid))

    def _target_widget(self):
        return self.view.focusProxy() or self.view

    def handle_command(self, cmd: dict) -> None:
        op = str(cmd.get('cmd') or '')
        if op == 'resize':
            w = max(240, min(900, int(cmd.get('width') or self.width)))
            h = max(180, min(900, int(cmd.get('height') or self.height)))
            if w != self.width or h != self.height:
                self.width, self.height = w, h
                self.view.resize(w, h)
                self.schedule_grab(60)
        elif op == 'open':
            if cmd.get('width') or cmd.get('height'):
                w = max(240, min(900, int(cmd.get('width') or self.width)))
                h = max(180, min(900, int(cmd.get('height') or self.height)))
                if w != self.width or h != self.height:
                    self.width, self.height = w, h
                    self.view.resize(w, h)
            if 'zoom' in cmd and cmd['zoom']:
                self.view.setZoomFactor(max(0.5, min(2.0, float(cmd['zoom']))))
            self.open_url(str(cmd.get('url') or ''))
        elif op == 'click':
            x = max(0.0, min(float(self.width), float(cmd.get('x') or 0)))
            y = max(0.0, min(float(self.height), float(cmd.get('y') or 0)))
            target = self._target_widget()
            pos = QPointF(x, y)
            gpos = QPointF(self.view.mapToGlobal(pos.toPoint()))
            QApplication.sendEvent(
                target,
                QMouseEvent(QEvent.Type.MouseButtonPress, pos, gpos, Qt.LeftButton, Qt.LeftButton, Qt.NoModifier),
            )
            QApplication.sendEvent(
                target,
                QMouseEvent(QEvent.Type.MouseButtonRelease, pos, gpos, Qt.LeftButton, Qt.NoButton, Qt.NoModifier),
            )
            self.schedule_grab(70)
            QTimer.singleShot(220, lambda: self.schedule_grab(0))
        elif op == 'scroll':
            dx = float(cmd.get('dx') or 0)
            dy = float(cmd.get('dy') or 0)
            x = max(0.0, min(float(self.width), float(cmd.get('x') or self.width / 2)))
            y = max(0.0, min(float(self.height), float(cmd.get('y') or self.height / 2)))
            target = self._target_widget()
            pos = QPointF(x, y)
            gpos = QPointF(self.view.mapToGlobal(pos.toPoint()))
            wheel = QWheelEvent(
                pos,
                gpos,
                QPoint(int(round(dx)), int(round(dy))),
                QPoint(int(round(dx)), int(round(dy))),
                Qt.NoButton,
                Qt.NoModifier,
                Qt.ScrollUpdate,
                False,
            )
            QApplication.sendEvent(target, wheel)
            # Also nudge document scroll smoothly when WheelEvent lands on pages blocking synthetic pixel deltas.
            scroll_x = int(round(-dx))
            scroll_y = int(round(-dy))
            self.page.runJavaScript(
                f'(function(){{window.scrollBy({scroll_x},{scroll_y});}})()',
            )
            self.schedule_grab(45)
            QTimer.singleShot(160, lambda: self.schedule_grab(0))
        elif op == 'back':
            if self.page.history().canGoBack():
                self.view.back()
                self.schedule_grab(70)
        elif op == 'forward':
            if self.page.history().canGoForward():
                self.view.forward()
                self.schedule_grab(70)
        elif op == 'reload':
            if self.requested_url:
                self.view.reload()
        elif op == 'mute':
            self.page.setAudioMuted(bool(cmd.get('muted', True)))
            self._emit_meta()
        elif op == 'stop':
            self.view.stop()
            self.pulse_timer.stop()
            self.loading = False
            self._emit_meta()
        elif op == 'quit':
            self.app.quit()

    def _pump_stdin(self) -> None:
        while not self._cmd_q.empty():
            cmd = self._cmd_q.get_nowait()
            if cmd is None:
                self.app.quit()
                return
            self.handle_command(cmd)


def main() -> int:
    signal.signal(signal.SIGTERM, lambda *_: QApplication.quit())
    app = QApplication(sys.argv[:1])
    app.setQuitOnLastWindowClosed(False)
    ctrl = WebPreviewController(app)
    ctrl._emit({'event': 'ready'})
    return app.exec()


if __name__ == '__main__':
    raise SystemExit(main())
