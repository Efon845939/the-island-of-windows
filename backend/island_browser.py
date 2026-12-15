#!/usr/bin/env python3
"""Offscreen QtWebEngine browser for Dynamic Island: multi-tab, persistent session, DPI proxy, RAM HTTP streaming & AI automation."""
from __future__ import annotations

from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import queue
import secrets
import socket
import sys
import threading
import time
import urllib.parse
import zlib

if str(Path(__file__).resolve().parents[1]) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from backend.win_paths import CREATE_NO_WINDOW, IS_WINDOWS, app_data_dir, cache_dir

RUNTIME_DIR = cache_dir()
CTL_PATH = RUNTIME_DIR / "browser_ctl.json"
FRAME_PATH = RUNTIME_DIR / "browser-frame.jpg"
FRAME_TMP = RUNTIME_DIR / "browser-frame.tmp.jpg"
PROFILE_DIR = RUNTIME_DIR / "browser-profile"
SESSION_DIR = app_data_dir()
SESSION_PATH = SESSION_DIR / "browser_session.json"
DEFAULT_HOME = "https://www.google.com"


def _probe_local_proxy(ports: tuple[int, ...] = (1081, 1080)) -> int:
    for port in ports:
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.08):
                return port
        except OSError:
            continue
    return 0


def _load_initial_session() -> dict:
    try:
        if SESSION_PATH.is_file():
            data = json.loads(SESSION_PATH.read_text(encoding="utf-8", errors="replace"))
            if isinstance(data, dict):
                return data
    except Exception:
        pass
    return {}


def _parse_viewport(raw_vp) -> tuple[int, int]:
    if isinstance(raw_vp, (list, tuple)) and len(raw_vp) >= 2:
        try:
            w = max(240, min(1920, int(round(float(raw_vp[0])))))
            h = max(180, min(1200, int(round(float(raw_vp[1])))))
            return w, h
        except Exception:
            pass
    return 646, 486


def _compute_render_size(w: int, h: int) -> tuple[int, int]:
    cw = max(240, min(1920, int(round(float(w or 646)))))
    ch = max(180, min(1200, int(round(float(h or 486)))))
    base_scale = 1.0 if cw >= 920 else 1.15
    scale = max(base_scale, 920.0 / cw, 420.0 / ch)
    rw = max(240, int(round(cw * scale)))
    rh = max(180, int(round(ch * scale)))
    if rw > 1680:
        f = 1680.0 / rw
        rw = 1680
        rh = max(180, int(round(rh * f)))
    if rh > 1080:
        f = 1080.0 / rh
        rh = 1080
        rw = max(240, int(round(rw * f)))
    return rw, rh


_BOOT_SESSION = _load_initial_session()
_BOOT_DPI = bool(_BOOT_SESSION.get("dpi", True))
_BOOT_VIEWPORT = _parse_viewport(_BOOT_SESSION.get("viewport"))
for _arg in sys.argv[2:]:
    if _arg == "--dpi=1":
        _BOOT_DPI = True
    elif _arg == "--dpi=0":
        _BOOT_DPI = False
    elif _arg.startswith("--viewport="):
        parts = _arg.split("=", 1)[1].split("x", 1)
        if len(parts) == 2:
            _BOOT_VIEWPORT = _parse_viewport(parts)

_ACTIVE_PROXY_PORT = _probe_local_proxy() if _BOOT_DPI else 0

_chromium_flags = [
    "--disable-gpu",
    "--disable-gpu-compositing",
    "--disable-vulkan",
]
if _BOOT_DPI:
    if _ACTIVE_PROXY_PORT:
        _chromium_flags.append(f"--proxy-server=socks5://127.0.0.1:{_ACTIVE_PROXY_PORT}")
        _chromium_flags.append("--proxy-bypass-list=127.0.0.1;localhost;::1")
    else:
        _chromium_flags.append("--dns-over-https-mode=secure")
        _chromium_flags.append("--dns-over-https-templates=https://cloudflare-dns.com/dns-query")

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = " ".join(_chromium_flags)

from PySide6.QtCore import QBuffer, QByteArray, QEvent, QIODevice, QPoint, QPointF, QTimer, QUrl, Qt
from PySide6.QtGui import QColor, QKeyEvent, QMouseEvent, QWheelEvent
from PySide6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineSettings
from PySide6.QtWebEngineWidgets import QWebEngineView
from PySide6.QtWidgets import QApplication

EXTRACT_JS = r"""
JSON.stringify((() => {
  const title = document.title || '';
  const url = location.href || '';
  const mainRoot = document.querySelector('#rso, #search, #contents, main, article') || document.body;
  const rawText = mainRoot ? (mainRoot.innerText || mainRoot.textContent || '') : '';
  const text = rawText.replace(/\n{3,}/g, '\n\n').trim().slice(0, 2200);
  const items = [];
  for (const old of document.querySelectorAll('[data-island-id]')) old.removeAttribute('data-island-id');
  const seen = new Set();
  const seenEls = new WeakSet();
  const targets = {};
  window.__islandTargets = targets;
  const isNavBoilerplate = (el, label) => {
    const h = (el.href || '').toLowerCase();
    if (h && (h.includes('support.google.') || h.includes('accounts.google.') || h.includes('policies.google.') || h.includes('/intl/') || h.includes('preferences'))) return true;
    const low = label.toLowerCase();
    return low === 'erişilebilirlik yardımı' || low === 'oturum açın' || low === 'google uygulamaları' || low === 'temizle' || low === 'harf çevirme aracı' || low === 'sesle arama yapın' || low === 'görselle arama';
  };
  let nextId = 1;
  const addEl = (el, customLabel, customSite) => {
    if (!el || seenEls.has(el) || items.length >= 22) return;
    const r = el.getBoundingClientRect();
    if (r.width <= 0 || r.height <= 0) return;
    const tag = el.tagName.toLowerCase();
    const label = (customLabel || el.innerText || el.getAttribute('aria-label') || el.getAttribute('placeholder') || el.getAttribute('value') || el.getAttribute('title') || el.getAttribute('name') || '').replace(/\s+/g, ' ').trim().slice(0, 90);
    if (!label && tag !== 'input' && tag !== 'textarea') return;
    if (isNavBoilerplate(el, label)) return;
    const fullHref = tag === 'a' ? (el.href || '') : '';
    const rawHref = fullHref.slice(0, 140);
    const site = (customSite || '').replace(/\s+/g, ' ').trim().slice(0, 80);
    const key = tag + '|' + label + '|' + (site || fullHref);
    if (seen.has(key)) return;
    seen.add(key);
    seenEls.add(el);
    const idVal = String(nextId++);
    el.setAttribute('data-island-id', idVal);
    targets[idVal] = { el, href: fullHref, label, site };
    const entry = {
      tag,
      label,
      selector: '[data-island-id="' + idVal + '"]',
      href: rawHref
    };
    if (site) entry.site = site;
    items.push(entry);
  };
  // 1) Primary inputs first (including <input> elements without explicit type="text")
  const inputCands = Array.from(document.querySelectorAll('textarea, input:not([type="hidden"]):not([type="submit"]):not([type="button"]):not([type="checkbox"]):not([type="radio"]):not([type="file"]):not([type="image"]):not([type="reset"])'));
  inputCands.sort((a, b) => {
    const score = (el) => {
      const m = ((el.getAttribute('name') || '') + ' ' + (el.getAttribute('placeholder') || '') + ' ' + (el.getAttribute('aria-label') || '') + ' ' + (el.type || '')).toLowerCase();
      if (m.includes('search') || m.includes('ara') || (el.getAttribute('name') || '').toLowerCase() === 'q') return 0;
      return 1;
    };
    return score(a) - score(b);
  });
  for (const inp of inputCands) {
    if (items.length >= 2) break;
    addEl(inp);
  }
  // 2) Google / YouTube / article result links (prioritize real links with headings + visible <cite> domain)
  for (const h3 of document.querySelectorAll('#rso h3, #search h3, main h3')) {
    const a = h3.closest('a[href]');
    if (!a) continue;
    const box = a.closest('.MjjYud, .g, [data-hveid]') || a.parentElement;
    const cite = box ? box.querySelector('cite') : null;
    addEl(a, h3.innerText, cite ? cite.innerText : '');
  }
  for (const a of document.querySelectorAll('#contents a#video-title, #rso a[href], #search a[href], main a[href], article a[href]')) {
    if (a.closest('[role="navigation"]')) continue;
    const h = (a.getAttribute('href') || '');
    if (!h || h.startsWith('#') || h.startsWith('/search?')) continue;
    addEl(a);
  }
  // 3) Fallback buttons and remaining visible links
  if (items.length < 14) {
    for (const el of document.querySelectorAll('a[href], button, input[type="submit"], [role="button"]')) {
      if (items.length >= 20) break;
      addEl(el);
    }
  }
  return { url, title, text, elements: items };
})())
"""

SITE_SHORTCUTS = {
    "web": "https://www.google.com",
    "webe": "https://www.google.com",
    "google": "https://www.google.com",
    "anasayfa": "https://www.google.com",
    "ana sayfa": "https://www.google.com",
    "youtube": "https://www.youtube.com",
    "yt": "https://www.youtube.com",
    "gmail": "https://mail.google.com",
    "mail": "https://mail.google.com",
    "github": "https://github.com",
    "reddit": "https://www.reddit.com",
    "twitch": "https://www.twitch.tv",
    "roblox": "https://www.roblox.com",
    "discord": "https://discord.com/app",
    "x": "https://x.com",
    "twitter": "https://x.com",
    "wikipedia": "https://tr.wikipedia.org",
    "vikipedi": "https://tr.wikipedia.org",
    "instagram": "https://www.instagram.com",
}


def normalize_url(raw: str) -> str:
    s = str(raw or "").strip()
    if not s or s == "__restore__":
        return DEFAULT_HOME
    low = s.lower()
    if low in SITE_SHORTCUTS:
        return SITE_SHORTCUTS[low]
    if "://" in s:
        return s
    if " " not in s and "." in s:
        return "https://" + s
    return "https://www.google.com/search?q=" + urllib.parse.quote_plus(s) + "&safe=off"


class IslandWebPage(QWebEnginePage):
    def createWindow(self, _type):
        tmp = QWebEnginePage(self.profile(), self)

        def _redirect(u):
            s = u.toString()
            if s and s != "about:blank":
                self.setUrl(u)
                QTimer.singleShot(0, tmp.deleteLater)

        tmp.urlChanged.connect(_redirect)
        QTimer.singleShot(3000, tmp.deleteLater)
        return tmp


class _TabRecord:
    def __init__(self, tab_id: str, url: str, title: str = "", page: IslandWebPage | None = None) -> None:
        self.id = tab_id
        self.url = url
        self.title = title or url
        self.page = page
        self.loading = False


class IslandBrowserEngine:
    def __init__(self, initial_url: str = "__restore__") -> None:
        PROFILE_DIR.mkdir(parents=True, exist_ok=True)
        RUNTIME_DIR.mkdir(parents=True, exist_ok=True)
        SESSION_DIR.mkdir(parents=True, exist_ok=True)
        self.profile = QWebEngineProfile("IslandBrowser")
        self.profile.setPersistentStoragePath(str(PROFILE_DIR))
        self.profile.setCachePath(str(PROFILE_DIR / "cache"))
        if IS_WINDOWS:
            self.profile.setHttpUserAgent(
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
            )

        self.view = QWebEngineView()
        self.view.setContentsMargins(0, 0, 0, 0)
        self._req_w, self._req_h = _BOOT_VIEWPORT
        rw, rh = _compute_render_size(self._req_w, self._req_h)
        self.view.resize(rw, rh)
        self._zoom = max(0.5, min(2.0, float(_BOOT_SESSION.get("zoom") or 1.0)))
        self.dpi_enabled = _BOOT_DPI
        self.proxy_port = _ACTIVE_PROXY_PORT
        self.http_port = 0
        self.http_token = secrets.token_urlsafe(24)

        self._load_waiters: list[tuple[threading.Event, dict]] = []
        self._frame_cond = threading.Condition()
        self._frame_bytes: bytes = b""
        self._last_frame_at = 0.0
        self._last_disk_at = 0.0
        self._dirty_until = time.monotonic() + 2.0
        self._last_crc = 0
        self.frame_seq = 0
        self.meta_epoch = 1

        self._next_tab_num = 1
        self.tabs: list[_TabRecord] = []
        self.active_tab = 0
        self._save_pending = False

        self._restore_or_init_tabs(initial_url)
        self.view.show()

    def _new_tab_id(self) -> str:
        tid = f"tab_{self._next_tab_num}"
        self._next_tab_num += 1
        return tid

    def _attach_page(self, tab: _TabRecord) -> IslandWebPage:
        page = IslandWebPage(self.profile, self.view)
        page.setBackgroundColor(QColor("#121216"))
        s = page.settings()
        s.setAttribute(QWebEngineSettings.JavascriptEnabled, True)
        s.setAttribute(QWebEngineSettings.LocalStorageEnabled, True)
        s.setAttribute(QWebEngineSettings.PlaybackRequiresUserGesture, False)

        page.loadStarted.connect(lambda _t=tab: self._on_tab_load_started(_t))
        page.loadProgress.connect(lambda _p, _t=tab: self._on_tab_progress(_t))
        page.loadFinished.connect(lambda ok, _t=tab: self._on_tab_load_finished(_t, ok))
        page.urlChanged.connect(lambda u, _t=tab: self._on_tab_url_changed(_t, u))
        page.titleChanged.connect(lambda ttl, _t=tab: self._on_tab_title_changed(_t, ttl))
        tab.page = page
        return page

    def _current_tab(self) -> _TabRecord:
        if not self.tabs:
            t = _TabRecord(self._new_tab_id(), DEFAULT_HOME)
            self.tabs.append(t)
            self.active_tab = 0
        self.active_tab = max(0, min(len(self.tabs) - 1, self.active_tab))
        return self.tabs[self.active_tab]

    def _activate_tab(self, idx: int, load_if_lazy: bool = True) -> _TabRecord:
        if not self.tabs:
            self._current_tab()
        self.active_tab = max(0, min(len(self.tabs) - 1, idx))
        tab = self.tabs[self.active_tab]
        created = tab.page is None
        if created:
            self._attach_page(tab)
        self.view.setPage(tab.page)
        self.view.setZoomFactor(self._zoom)
        if created and load_if_lazy and tab.url:
            tab.page.setUrl(QUrl(tab.url))
        self.mark_dirty(1.5)
        self._bump_meta()
        self._schedule_save_session()
        QTimer.singleShot(30, lambda: self.grab_frame(force=True))
        return tab

    def _restore_or_init_tabs(self, initial_url: str) -> None:
        saved_tabs = _BOOT_SESSION.get("tabs")
        if isinstance(saved_tabs, list):
            for raw_t in saved_tabs[:12]:
                if isinstance(raw_t, dict):
                    u = str(raw_t.get("url") or "").strip()
                    if u and not u.startswith("about:blank"):
                        self.tabs.append(_TabRecord(self._new_tab_id(), u, str(raw_t.get("title") or u)))
        if not self.tabs:
            self.tabs.append(_TabRecord(self._new_tab_id(), DEFAULT_HOME, "Google"))
            self.active_tab = 0
        else:
            saved_idx = int(_BOOT_SESSION.get("active") or 0)
            self.active_tab = max(0, min(len(self.tabs) - 1, saved_idx))

        raw_init = str(initial_url or "").strip()
        if raw_init and raw_init not in ("__restore__", "about:blank"):
            target_url = normalize_url(raw_init)
            tab = self._current_tab()
            tab.url = target_url
        self._activate_tab(self.active_tab, load_if_lazy=True)

    def _schedule_save_session(self) -> None:
        if self._save_pending:
            return
        self._save_pending = True
        QTimer.singleShot(250, self._save_session_now)

    def _save_session_now(self) -> None:
        self._save_pending = False
        try:
            SESSION_DIR.mkdir(parents=True, exist_ok=True)
            data = {
                "tabs": [{"url": t.url or DEFAULT_HOME, "title": t.title or t.url or "Yeni Sekme"} for t in self.tabs[:12]],
                "active": int(self.active_tab),
                "zoom": round(float(self._zoom), 2),
                "dpi": bool(self.dpi_enabled),
                "viewport": [int(self._req_w), int(self._req_h)],
            }
            tmp = SESSION_PATH.with_suffix(".tmp")
            tmp.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
            if not IS_WINDOWS:
                os.chmod(tmp, 0o600)
            os.replace(tmp, SESSION_PATH)
        except OSError:
            pass

    def _bump_meta(self) -> None:
        with self._frame_cond:
            self.meta_epoch += 1
            self._frame_cond.notify_all()

    def _on_tab_load_started(self, tab: _TabRecord) -> None:
        tab.loading = True
        if tab is self._current_tab():
            self.mark_dirty(2.0)
            self._bump_meta()

    def _on_tab_progress(self, tab: _TabRecord) -> None:
        if tab is self._current_tab():
            self.mark_dirty(0.8)

    def _on_tab_url_changed(self, tab: _TabRecord, u: QUrl) -> None:
        s = u.toString()
        if s and s != "about:blank":
            tab.url = s
            self._schedule_save_session()
            if tab is self._current_tab():
                self._bump_meta()

    def _on_tab_title_changed(self, tab: _TabRecord, ttl: str) -> None:
        if ttl:
            tab.title = ttl[:80]
            self._schedule_save_session()
            if tab is self._current_tab():
                self._bump_meta()

    def _on_tab_load_finished(self, tab: _TabRecord, ok: bool) -> None:
        tab.loading = False
        cur_u = tab.page.url().toString() if tab.page else tab.url
        if cur_u and cur_u != "about:blank":
            tab.url = cur_u
        cur_t = tab.page.title() if tab.page else tab.title
        if cur_t:
            tab.title = cur_t[:80]
        self._schedule_save_session()
        if tab is self._current_tab():
            self.mark_dirty(0.9)
            self.grab_frame(force=True)
            waiters = self._load_waiters[:]
            self._load_waiters.clear()
            for ev, res in waiters:
                res["loaded"] = bool(ok)
                res["url"] = tab.url
                res["title"] = tab.title
                ev.set()

    def mark_dirty(self, seconds: float = 1.0) -> None:
        deadline = time.monotonic() + max(0.15, seconds)
        if deadline > self._dirty_until:
            self._dirty_until = deadline

    def grab_frame(self, force: bool = False) -> None:
        now = time.monotonic()
        tab = self._current_tab()
        active = tab.loading or now < self._dirty_until
        min_gap = 0.032 if active else 0.75
        if not force and (now - self._last_frame_at) < min_gap:
            return
        self._last_frame_at = now
        try:
            pm = self.view.grab()
            if pm.isNull():
                return
            ba = QByteArray()
            buf = QBuffer(ba)
            buf.open(QIODevice.WriteOnly)
            pm.save(buf, "JPG", 75)
            buf.close()
            raw = bytes(ba)
            crc = zlib.crc32(raw)
            if not force and crc == self._last_crc and self._frame_bytes:
                return
            self._last_crc = crc
            with self._frame_cond:
                self._frame_bytes = raw
                self.frame_seq += 1
                self._frame_cond.notify_all()
            # Fallback frame file (throttled when HTTP loopback is serving QML cleanly)
            if force or (now - self._last_disk_at) > 0.35 or not FRAME_PATH.exists():
                self._last_disk_at = now
                with open(FRAME_TMP, "wb") as fh:
                    fh.write(raw)
                os.replace(FRAME_TMP, FRAME_PATH)
        except Exception:
            pass

    def _run_js(self, script: str, cb, fallback: dict | None = None) -> None:
        def _handle(raw):
            if isinstance(raw, dict):
                cb(raw)
                return
            if isinstance(raw, str):
                try:
                    parsed = json.loads(raw)
                    if isinstance(parsed, dict):
                        cb(parsed)
                        return
                except Exception:
                    pass
            cb(fallback if fallback is not None else {"ok": False, "error": "JS sonucu okunamadı."})

        self.view.page().runJavaScript(script, _handle)

    def navigate(self, raw_url: str) -> None:
        if str(raw_url or "").strip() == "__restore__":
            return
        url = normalize_url(raw_url)
        tab = self._current_tab()
        tab.url = url
        self.mark_dirty(1.8)
        self._schedule_save_session()
        self.view.setUrl(QUrl(url))
        QTimer.singleShot(60, lambda: self.grab_frame(force=True))

    def _target_widget(self):
        return self.view.focusProxy() or self.view

    def _tabs_payload(self) -> list[dict]:
        return [
            {
                "id": t.id,
                "index": idx,
                "url": t.url,
                "title": (t.title or t.url or "Yeni Sekme")[:42],
                "loading": bool(t.loading),
                "active": idx == self.active_tab,
            }
            for idx, t in enumerate(self.tabs)
        ]

    def _state_payload(self, extra: dict | None = None) -> dict:
        tab = self._current_tab()
        live_url = self.view.url().toString() if self.view.page() else tab.url
        live_title = self.view.title() if self.view.page() else tab.title
        out = {
            "ok": True,
            "running": True,
            "url": live_url if (live_url and live_url != "about:blank") else tab.url,
            "title": live_title or tab.title,
            "zoom": round(float(self._zoom), 2),
            "loading": bool(tab.loading),
            "frame": str(FRAME_PATH),
            "seq": self.frame_seq,
            "metaEpoch": self.meta_epoch,
            "httpPort": self.http_port,
            "httpToken": self.http_token,
            "dpi": bool(self.dpi_enabled),
            "dpiProxyPort": int(self.proxy_port),
            "activeTab": int(self.active_tab),
            "tabs": self._tabs_payload(),
        }
        if extra:
            out.update(extra)
        return out

    def _finish_with_snapshot(self, done_cb, base_extra: dict | None = None) -> None:
        def _after_extract(data):
            self.grab_frame(force=True)
            merged = dict(base_extra or {})
            if isinstance(data, dict):
                for k in ("url", "title", "text", "elements"):
                    if k in data:
                        merged[k] = data[k]
            done_cb(self._state_payload(merged))

        self._run_js(
            EXTRACT_JS,
            _after_extract,
            fallback={"url": self._current_tab().url, "title": self._current_tab().title, "text": "", "elements": []},
        )

    def _apply_viewport(self, w, h, force_grab: bool = False) -> tuple[int, int]:
        try:
            vw = max(240, min(1920, int(round(float(w or self._req_w or 646)))))
            vh = max(180, min(1200, int(round(float(h or self._req_h or 486)))))
        except Exception:
            return self.view.width(), self.view.height()
        self._req_w, self._req_h = vw, vh
        rw, rh = _compute_render_size(vw, vh)
        if rw != self.view.width() or rh != self.view.height():
            self.view.resize(rw, rh)
            self._last_crc = 0
            self.mark_dirty(1.4)
            self._schedule_save_session()
            QTimer.singleShot(35, lambda: self.grab_frame(force=True))
            QTimer.singleShot(110, lambda: self.grab_frame(force=True))
        elif force_grab:
            QTimer.singleShot(25, lambda: self.grab_frame(force=True))
        return rw, rh

    def _maybe_apply_req_viewport(self, req: dict) -> None:
        vw = req.get("viewportW") or req.get("vw")
        vh = req.get("viewportH") or req.get("vh")
        if vw and vh:
            self._apply_viewport(vw, vh)

    def handle_command(self, req: dict, done_cb) -> None:
        cmd = str(req.get("cmd") or "").strip().lower()
        if cmd in ("open", "new_tab", "switch_tab", "status", "ping", "show", "set_dpi"):
            self._maybe_apply_req_viewport(req)
        if cmd in ("ping", "status", "show"):
            self.grab_frame()
            done_cb(self._state_payload())
            return
        if cmd == "close":
            self._save_session_now()
            done_cb({"ok": True, "closed": True})
            QTimer.singleShot(40, QApplication.quit)
            return
        if cmd == "set_dpi":
            want = bool(req.get("enabled", not self.dpi_enabled))
            self.dpi_enabled = want
            self._save_session_now()
            self._bump_meta()
            done_cb(self._state_payload({"dpi": want, "restarting": True}))
            def _reexec():
                try:
                    if CTL_PATH.exists():
                        CTL_PATH.unlink()
                except OSError:
                    pass
                import subprocess
                kw = {"stdin": subprocess.DEVNULL, "stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL, "creationflags": CREATE_NO_WINDOW}
                if not IS_WINDOWS:
                    kw["start_new_session"] = True
                subprocess.Popen(
                    [sys.executable, str(Path(__file__).resolve()), "__restore__", f"--dpi={1 if want else 0}", f"--viewport={self._req_w}x{self._req_h}"],
                    **kw,
                )
                QApplication.quit()
            QTimer.singleShot(80, _reexec)
            return
        if cmd == "new_tab":
            raw_u = str(req.get("url") or DEFAULT_HOME).strip() or DEFAULT_HOME
            target_u = normalize_url(raw_u)
            tab = _TabRecord(self._new_tab_id(), target_u, "Yeni Sekme")
            self.tabs.append(tab)
            self._activate_tab(len(self.tabs) - 1, load_if_lazy=True)
            done_cb(self._state_payload())
            return
        if cmd == "switch_tab":
            idx = req.get("index")
            if idx is None and req.get("id"):
                tid = str(req.get("id"))
                idx = next((i for i, t in enumerate(self.tabs) if t.id == tid), self.active_tab)
            idx = int(idx or 0)
            self._activate_tab(idx, load_if_lazy=True)
            self._finish_with_snapshot(done_cb)
            return
        if cmd == "close_tab":
            idx = int(req.get("index", self.active_tab))
            if 0 <= idx < len(self.tabs):
                victim = self.tabs.pop(idx)
                if not self.tabs:
                    self.tabs.append(_TabRecord(self._new_tab_id(), DEFAULT_HOME, "Google"))
                    self.active_tab = 0
                elif idx <= self.active_tab:
                    self.active_tab = max(0, self.active_tab - 1)
                self._activate_tab(self.active_tab, load_if_lazy=True)
                if victim.page is not None:
                    p = victim.page
                    victim.page = None
                    QTimer.singleShot(0, p.deleteLater)
            done_cb(self._state_payload())
            return
        if cmd == "resize":
            rw, rh = self._apply_viewport(req.get("width") or req.get("viewportW"), req.get("height") or req.get("viewportH"), force_grab=True)
            done_cb(self._state_payload({"width": rw, "height": rh}))
            return
        if cmd == "zoom":
            z = max(0.5, min(2.0, float(req.get("factor") or 1.0)))
            self._zoom = z
            self.view.setZoomFactor(z)
            self._schedule_save_session()
            self.mark_dirty(0.6)
            self._bump_meta()
            QTimer.singleShot(25, lambda: self.grab_frame(force=True))
            done_cb(self._state_payload({"zoom": round(z, 2)}))
            return
        if cmd == "back":
            self.mark_dirty(1.2)
            self.view.back()
            QTimer.singleShot(220, lambda: self._finish_with_snapshot(done_cb))
            return
        if cmd == "forward":
            self.mark_dirty(1.2)
            self.view.forward()
            QTimer.singleShot(120, lambda: self.grab_frame(force=True))
            done_cb(self._state_payload())
            return
        if cmd == "reload":
            self.mark_dirty(1.5)
            self.view.reload()
            QTimer.singleShot(120, lambda: self.grab_frame(force=True))
            done_cb(self._state_payload())
            return
        if cmd == "mouse_click":
            nx = max(0.0, min(1.0, float(req.get("nx") or 0.5)))
            ny = max(0.0, min(1.0, float(req.get("ny") or 0.5)))
            px = nx * self.view.width()
            py = ny * self.view.height()
            w = self._target_widget()
            pos = QPointF(px, py)
            gpos = self.view.mapToGlobal(pos.toPoint())
            press = QMouseEvent(QEvent.MouseButtonPress, pos, QPointF(gpos), Qt.LeftButton, Qt.LeftButton, Qt.NoModifier)
            rel = QMouseEvent(QEvent.MouseButtonRelease, pos, QPointF(gpos), Qt.LeftButton, Qt.NoButton, Qt.NoModifier)
            QApplication.sendEvent(w, press)
            QApplication.sendEvent(w, rel)
            self.mark_dirty(1.2)
            QTimer.singleShot(50, lambda: self.grab_frame(force=True))
            done_cb(self._state_payload())
            return
        if cmd == "wheel":
            dy = float(req.get("dy") or 0.0)
            dx = float(req.get("dx") or 0.0)
            nx = max(0.0, min(1.0, float(req.get("nx") if req.get("nx") is not None else 0.5)))
            ny = max(0.0, min(1.0, float(req.get("ny") if req.get("ny") is not None else 0.5)))
            px = nx * self.view.width()
            py = ny * self.view.height()
            step_y = int(round(-dy)) if dy else 0
            step_x = int(round(-dx)) if dx else 0
            if step_y == 0 and step_x == 0:
                step_y = 220
            self.mark_dirty(0.9)
            js = f"""
            JSON.stringify((() => {{
              const dx = {step_x}, dy = {step_y}, px = {px:.1f}, py = {py:.1f};
              let el = document.elementFromPoint(px, py);
              while (el && el !== document.documentElement && el !== document.body) {{
                const st = getComputedStyle(el);
                const canY = dy !== 0 && (st.overflowY === 'auto' || st.overflowY === 'scroll') && el.scrollHeight > el.clientHeight + 2;
                const canX = dx !== 0 && (st.overflowX === 'auto' || st.overflowX === 'scroll') && el.scrollWidth > el.clientWidth + 2;
                if (canY || canX) {{
                  const py0 = el.scrollTop, px0 = el.scrollLeft;
                  if (canY) el.scrollTop += dy;
                  if (canX) el.scrollLeft += dx;
                  if (el.scrollTop !== py0 || el.scrollLeft !== px0) return {{moved: true, kind: 'container'}};
                }}
                el = el.parentElement;
              }}
              const se = document.scrollingElement || document.documentElement || document.body;
              if (se) {{
                const py0 = se.scrollTop, px0 = se.scrollLeft;
                se.scrollTop += dy;
                se.scrollLeft += dx;
                window.scrollBy(dx, dy);
                if (se.scrollTop !== py0 || se.scrollLeft !== px0) return {{moved: true, kind: 'root'}};
              }}
              return {{moved: false}};
            }})())
            """

            def _after_wheel(data):
                if not data.get("moved"):
                    tgt = self._target_widget()
                    pos = QPointF(px, py)
                    gpos = QPointF(self.view.mapToGlobal(pos.toPoint()))
                    ev = QWheelEvent(
                        pos,
                        gpos,
                        QPoint(),
                        QPoint(int(round(dx)), int(round(dy))),
                        Qt.NoButton,
                        Qt.NoModifier,
                        Qt.NoScrollPhase,
                        False,
                    )
                    QApplication.sendEvent(tgt, ev)
                QTimer.singleShot(18, lambda: self.grab_frame(force=True))
                done_cb({"ok": True, "seq": self.frame_seq, "moved": bool(data.get("moved"))})

            self._run_js(js, _after_wheel, fallback={"moved": False})
            return
        if cmd == "key":
            text = str(req.get("text") or "")
            key = int(req.get("key") or 0)
            w = self._target_widget()
            ev_p = QKeyEvent(QEvent.KeyPress, key, Qt.NoModifier, text)
            ev_r = QKeyEvent(QEvent.KeyRelease, key, Qt.NoModifier, text)
            QApplication.sendEvent(w, ev_p)
            QApplication.sendEvent(w, ev_r)
            self.mark_dirty(0.8)
            QTimer.singleShot(45, lambda: self.grab_frame(force=True))
            done_cb(self._state_payload())
            return
        if cmd == "open":
            raw_u = str(req.get("url") or "").strip()
            if not raw_u or raw_u == "__restore__":
                self._finish_with_snapshot(done_cb, {"loaded": not self._current_tab().loading})
                return
            url = normalize_url(raw_u)
            if req.get("new_tab"):
                tab = _TabRecord(self._new_tab_id(), url, "Yeni Sekme")
                self.tabs.append(tab)
                self._activate_tab(len(self.tabs) - 1, load_if_lazy=True)
            else:
                self.navigate(url)
            finished = [False]

            def finish_open(loaded: bool | None = None):
                if finished[0]:
                    return
                finished[0] = True
                extra = {"loaded": bool(loaded)} if loaded is not None else {"loading": True}
                self._finish_with_snapshot(done_cb, extra)

            class _Waiter:
                def set(self):
                    finish_open(True)

            self._load_waiters.append((_Waiter(), {}))
            QTimer.singleShot(6500, lambda: finish_open(None))
            return
        if cmd == "read":
            def _do_read():
                self._run_js(
                    EXTRACT_JS,
                    lambda data: done_cb(self._state_payload(data)),
                    fallback={"url": self._current_tab().url, "title": self._current_tab().title, "text": "", "elements": []},
                )
            if self._current_tab().loading:
                QTimer.singleShot(800, _do_read)
            else:
                _do_read()
            return
        if cmd == "click":
            target = json.dumps(str(req.get("target") or ""))
            js = f"""
            JSON.stringify((() => {{
              const q = {target}.trim();
              if (!q) return {{ok: false, error: 'Empty target'}};
              let el = null;
              let fallbackHref = '';
              let fallbackLabel = '';
              const idMatch = q.match(/^\\[?data-island-id\\s*=\\s*["']?(\\d+)["']?\\]?$/i) || (/^\\d+$/.test(q) ? [q, q] : null);
              const cached = window.__islandTargets || {{}};
              if (idMatch && cached[idMatch[1]]) {{
                const rec = cached[idMatch[1]];
                if (rec.el && rec.el.isConnected) el = rec.el;
                if (rec.href) fallbackHref = rec.href;
                if (rec.label) fallbackLabel = rec.label;
              }}
              if (!el) {{
                try {{ el = document.querySelector(q); }} catch (e) {{}}
              }}
              if (!el && idMatch && fallbackHref) {{
                for (const a of document.querySelectorAll('a[href]')) {{
                  if (a.href === fallbackHref) {{ el = a; break; }}
                }}
              }}
              if (!el && !idMatch) {{
                const ql = q.toLowerCase();
                for (const rec of Object.values(cached)) {{
                  const t = ((rec.label || '') + ' ' + (rec.site || '') + ' ' + (rec.href || '')).toLowerCase();
                  if (t.includes(ql)) {{
                    if (rec.el && rec.el.isConnected) {{ el = rec.el; break; }}
                    if (rec.href && !fallbackHref) {{ fallbackHref = rec.href; fallbackLabel = rec.label || q; }}
                  }}
                }}
              }}
              if (!el && !fallbackHref) {{
                const ql = q.toLowerCase();
                const links = Array.from(document.querySelectorAll('#rso a[href], #search a[href], a[href]'));
                for (const c of links) {{
                  const h3 = c.querySelector('h3');
                  const box = c.closest('.MjjYud, .g, [data-hveid]') || c.parentElement;
                  const cite = box ? box.querySelector('cite') : null;
                  const t = ((h3 ? h3.innerText : '') + ' ' + (cite ? cite.innerText : '') + ' ' + (c.innerText || '') + ' ' + (c.href || '')).replace(/\\s+/g, ' ').trim().toLowerCase();
                  if (t.includes(ql)) {{ el = c; break; }}
                }}
                if (!el) {{
                  const els = document.querySelectorAll('button, input[type="submit"], input[type="button"], [role="button"]');
                  for (const c of els) {{
                    const t = (c.innerText || c.getAttribute('aria-label') || c.value || '').replace(/\\s+/g, ' ').trim().toLowerCase();
                    if (t === ql || t.includes(ql)) {{ el = c; break; }}
                  }}
                }}
              }}
              if (!el && fallbackHref) {{
                window.location.href = fallbackHref;
                return {{ok: true, clicked: (fallbackLabel || q).trim().slice(0, 90), href: fallbackHref.slice(0, 140)}};
              }}
              if (!el) return {{ok: false, error: 'Element not found: ' + q}};
              const anchor = el.closest ? (el.closest('a[href]') || el) : el;
              anchor.scrollIntoView({{block: 'center'}});
              if (anchor.tagName === 'A' && anchor.target === '_blank') anchor.target = '_self';
              const href = anchor.href || '';
              anchor.click();
              return {{ok: true, clicked: (anchor.innerText || anchor.getAttribute('aria-label') || q).trim().slice(0, 90), href: href.slice(0, 140)}};
            }})())
            """
            def _on_click(data):
                self.mark_dirty(1.5)
                if data.get("ok"):
                    finished = [False]
                    start_url = self.view.url().toString()

                    def _finish_click(_loaded=None):
                        if finished[0]:
                            return
                        finished[0] = True
                        self._finish_with_snapshot(done_cb, data)

                    if data.get("href"):
                        engine_ref = self

                        class _ClickWaiter:
                            def set(self):
                                if engine_ref.view.url().toString() != start_url or not engine_ref._current_tab().loading:
                                    _finish_click(True)
                        self._load_waiters.append((_ClickWaiter(), {}))
                        QTimer.singleShot(2200, lambda: _finish_click(None))
                    else:
                        QTimer.singleShot(350, lambda: _finish_click(None))
                else:
                    done_cb(data)
            self._run_js(js, _on_click)
            return
        if cmd == "type":
            sel = json.dumps(str(req.get("selector") or ""))
            txt = json.dumps(str(req.get("text") or ""))
            submit = "true" if req.get("submit") else "false"
            js = f"""
            JSON.stringify((() => {{
              const q = {sel}.trim();
              const val = {txt};
              const badTypes = new Set(['hidden', 'submit', 'button', 'checkbox', 'radio', 'file', 'image', 'reset']);
              const isEditableInput = (cand) => {{
                if (!cand) return false;
                if (cand.isContentEditable) return true;
                const t = cand.tagName;
                if (t === 'TEXTAREA') return !cand.disabled && !cand.readOnly;
                if (t === 'INPUT') return !badTypes.has((cand.type || 'text').toLowerCase()) && !cand.disabled && !cand.readOnly;
                return false;
              }};
              let el = null;
              const idMatch = q.match(/^\\[?data-island-id\\s*=\\s*["']?(\\d+)["']?\\]?$/i) || (/^\\d+$/.test(q) ? [q, q] : null);
              const cached = window.__islandTargets || {{}};
              if (idMatch && cached[idMatch[1]] && isEditableInput(cached[idMatch[1]].el)) {{
                el = cached[idMatch[1]].el;
              }}
              if (!el && q) {{
                try {{
                  for (const cand of document.querySelectorAll(q)) {{
                    if (isEditableInput(cand)) {{ el = cand; break; }}
                  }}
                }} catch (e) {{}}
              }}
              if (!el) {{
                const ql = q.toLowerCase();
                const els = document.querySelectorAll('textarea, input:not([type="hidden"]):not([type="submit"]):not([type="button"]):not([type="checkbox"]):not([type="radio"]):not([type="file"]):not([type="image"]):not([type="reset"]), [contenteditable="true"]');
                for (const c of els) {{
                  if (!isEditableInput(c)) continue;
                  const r = c.getBoundingClientRect();
                  if (r.width <= 0 || r.height <= 0) continue;
                  const meta = ((c.getAttribute('placeholder') || '') + ' ' + (c.getAttribute('name') || '') + ' ' + (c.getAttribute('aria-label') || '') + ' ' + (c.getAttribute('title') || '')).toLowerCase();
                  if (ql && meta.includes(ql)) {{ el = c; break; }}
                }}
                if (!el) {{
                  for (const cand of els) {{
                    const r = cand.getBoundingClientRect();
                    const m = ((cand.getAttribute('name') || '') + ' ' + (cand.getAttribute('placeholder') || '') + ' ' + (cand.getAttribute('aria-label') || '') + ' ' + (cand.type || '')).toLowerCase();
                    if (isEditableInput(cand) && r.width > 0 && r.height > 0 && (m.includes('search') || m.includes('ara') || (cand.getAttribute('name') || '').toLowerCase() === 'q')) {{ el = cand; break; }}
                  }}
                }}
                if (!el) {{
                  for (const cand of document.querySelectorAll('textarea[name="q"], input[name="q"], input[name="search_query"], input[type="search"], textarea, input[type="text"]')) {{
                    const r = cand.getBoundingClientRect();
                    if (isEditableInput(cand) && r.width > 0 && r.height > 0) {{ el = cand; break; }}
                  }}
                }}
                if (!el) {{
                  for (const c of els) {{
                    const r = c.getBoundingClientRect();
                    if (isEditableInput(c) && r.width > 0 && r.height > 0) {{ el = c; break; }}
                  }}
                }}
              }}
              if (!el) return {{ok: false, error: 'Editable input not found: ' + q}};
              try {{
                el.focus();
                if (el.isContentEditable) {{
                  el.innerText = val;
                }} else {{
                  const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
                  const desc = Object.getOwnPropertyDescriptor(proto, 'value');
                  if (desc && desc.set) desc.set.call(el, val);
                  else el.value = val;
                }}
                el.dispatchEvent(new Event('input', {{bubbles: true}}));
                el.dispatchEvent(new Event('change', {{bubbles: true}}));
                if ({submit}) {{
                  if (el.form && typeof el.form.requestSubmit === 'function') el.form.requestSubmit();
                  else if (el.form) el.form.submit();
                  else el.dispatchEvent(new KeyboardEvent('keydown', {{key: 'Enter', code: 'Enter', keyCode: 13, which: 13, bubbles: true}}));
                }}
              }} catch (err) {{
                return {{ok: false, error: 'Input write error: ' + String(err && err.message || err)}};
              }}
              return {{ok: true, typed: val.length, submitted: {submit}}};
            }})())
            """
            def _on_type(data):
                self.mark_dirty(1.5)
                if data.get("ok") and req.get("submit"):
                    if not self._current_tab().loading:
                        w = self._target_widget()
                        QApplication.sendEvent(w, QKeyEvent(QEvent.KeyPress, Qt.Key_Return, Qt.NoModifier, "\r"))
                        QApplication.sendEvent(w, QKeyEvent(QEvent.KeyRelease, Qt.Key_Return, Qt.NoModifier, "\r"))
                    finished = [False]

                    def _finish_type():
                        if finished[0]:
                            return
                        finished[0] = True
                        self._finish_with_snapshot(done_cb, data)

                    class _TypeWaiter:
                        def set(self):
                            QTimer.singleShot(140, _finish_type)

                    self._load_waiters.append((_TypeWaiter(), {}))
                    QTimer.singleShot(2500, _finish_type)
                else:
                    QTimer.singleShot(90, lambda: self.grab_frame(force=True))
                    done_cb(self._state_payload(data))
            self._run_js(js, _on_type)
            return
        if cmd == "scroll":
            d = str(req.get("direction") or "down").lower()
            if d == "top":
                js = "window.scrollTo(0, 0); if(document.scrollingElement) document.scrollingElement.scrollTop = 0; JSON.stringify({ok: true, y: window.scrollY})"
            elif d == "bottom":
                js = "window.scrollTo(0, document.body.scrollHeight); JSON.stringify({ok: true, y: window.scrollY})"
            elif d == "up":
                js = "window.scrollBy(0, -Math.round(window.innerHeight * 0.75)); JSON.stringify({ok: true, y: window.scrollY})"
            else:
                js = "window.scrollBy(0, Math.round(window.innerHeight * 0.75)); JSON.stringify({ok: true, y: window.scrollY})"
            def _on_scroll(data):
                self.mark_dirty(0.8)
                QTimer.singleShot(50, lambda: self._finish_with_snapshot(done_cb, data))
            self._run_js(js, _on_scroll, fallback={"ok": True})
            return
        done_cb({"ok": False, "error": f"Unknown command: {cmd}"})


def main() -> int:
    initial_url = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] else "__restore__"
    app = QApplication(sys.argv)
    app.setApplicationName("DynamicIslandBrowser")
    engine = IslandBrowserEngine(initial_url)

    frame_timer = QTimer()
    frame_timer.timeout.connect(engine.grab_frame)
    frame_timer.start(35)

    cmd_queue: queue.Queue[tuple[dict, threading.Event, dict]] = queue.Queue()

    def pump_queue() -> None:
        while not cmd_queue.empty():
            req, ev, holder = cmd_queue.get_nowait()

            def _done(res: dict, _ev=ev, _h=holder) -> None:
                _h["res"] = res
                _ev.set()

            engine.handle_command(req, _done)

    timer = QTimer()
    timer.timeout.connect(pump_queue)
    timer.start(10)

    def _run_cmd(req: dict, timeout: float = 12.0) -> dict:
        ev = threading.Event()
        holder: dict = {}
        cmd_queue.put((req, ev, holder))
        ev.wait(timeout=timeout)
        return holder.get("res", {"ok": False, "error": "Browser timeout"})

    # Fast authenticated local loopback HTTP server (0 subprocess spawn, RAM frame delivery, instant /wait push)
    class _Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, *_args):
            pass

        def _authed(self, qs: dict) -> bool:
            hdr = self.headers.get("X-Island-Token", "")
            qtok = (qs.get("tok") or [""])[0]
            return bool(hdr and secrets.compare_digest(hdr, engine.http_token)) or bool(qtok and secrets.compare_digest(qtok, engine.http_token))

        def _send_bytes(self, code: int, ctype: str, data: bytes, cache: str = "no-store") -> None:
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", cache)
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            if not self._authed(qs):
                self._send_bytes(403, "application/json", b'{"error":"forbidden"}')
                return
            if parsed.path.startswith("/frame/"):
                with engine._frame_cond:
                    data = engine._frame_bytes
                if not data and FRAME_PATH.exists():
                    try:
                        data = FRAME_PATH.read_bytes()
                    except OSError:
                        data = b""
                if not data:
                    self._send_bytes(404, "text/plain", b"no frame")
                    return
                self._send_bytes(200, "image/jpeg", data, cache="private, max-age=60")
                return
            if parsed.path == "/wait":
                try:
                    last_seq = int((qs.get("seq") or ["-1"])[0])
                    last_meta = int((qs.get("meta") or ["-1"])[0])
                except ValueError:
                    last_seq, last_meta = -1, -1
                with engine._frame_cond:
                    if engine.frame_seq == last_seq and (last_meta < 0 or engine.meta_epoch == last_meta):
                        engine._frame_cond.wait(timeout=2.5)
                    payload = {
                        "ok": True,
                        "seq": engine.frame_seq,
                        "metaEpoch": engine.meta_epoch,
                        "url": engine._current_tab().url,
                        "title": engine._current_tab().title,
                        "loading": bool(engine._current_tab().loading),
                        "zoom": round(float(engine._zoom), 2),
                        "dpi": bool(engine.dpi_enabled),
                        "dpiProxyPort": int(engine.proxy_port),
                        "activeTab": int(engine.active_tab),
                        "tabs": engine._tabs_payload(),
                    }
                self._send_bytes(200, "application/json", json.dumps(payload, ensure_ascii=False).encode("utf-8"))
                return
            self._send_bytes(404, "application/json", b'{"error":"not found"}')

        def do_POST(self):
            parsed = urllib.parse.urlparse(self.path)
            qs = urllib.parse.parse_qs(parsed.query)
            if not self._authed(qs):
                self._send_bytes(403, "application/json", b'{"error":"forbidden"}')
                return
            if parsed.path != "/cmd":
                self._send_bytes(404, "application/json", b'{"error":"not found"}')
                return
            length = min(262144, max(0, int(self.headers.get("Content-Length") or 0)))
            raw = self.rfile.read(length).decode("utf-8", errors="replace")
            try:
                req = json.loads(raw) if raw else {}
            except Exception:
                self._send_bytes(400, "application/json", b'{"ok":false,"error":"bad json"}')
                return
            out = _run_cmd(req, timeout=12.0)
            self._send_bytes(200, "application/json", json.dumps(out, ensure_ascii=False).encode("utf-8"))

    http_srv = ThreadingHTTPServer(("127.0.0.1", 0), _Handler)
    http_srv.daemon_threads = True
    engine.http_port = int(http_srv.server_address[1])
    threading.Thread(target=http_srv.serve_forever, daemon=True).start()

    ctl_token = secrets.token_urlsafe(24)
    if CTL_PATH.exists():
        try:
            CTL_PATH.unlink()
        except OSError:
            pass
    CTL_PATH.parent.mkdir(parents=True, exist_ok=True)
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.bind(("127.0.0.1", 0))
    ctl_port = int(srv.getsockname()[1])
    srv.listen(8)
    CTL_PATH.write_text(
        json.dumps({"host": "127.0.0.1", "port": ctl_port, "token": ctl_token, "pid": os.getpid(), "httpPort": engine.http_port}),
        encoding="utf-8",
    )

    def serve() -> None:
        while True:
            try:
                conn, _ = srv.accept()
            except OSError:
                break
            try:
                chunks = []
                while True:
                    chunk = conn.recv(65536)
                    if not chunk:
                        break
                    chunks.append(chunk)
                    if b"\n" in chunk:
                        break
                raw = b"".join(chunks).decode("utf-8", errors="replace").strip()
                req = json.loads(raw) if raw else {}
                if not isinstance(req, dict) or not secrets.compare_digest(str(req.get("token") or ""), ctl_token):
                    conn.sendall(b'{"ok": false, "error": "forbidden"}\n')
                    continue
                out = _run_cmd(req, timeout=12.0)
                conn.sendall((json.dumps(out, ensure_ascii=False) + "\n").encode("utf-8"))
            except Exception as exc:
                try:
                    conn.sendall((json.dumps({"ok": False, "error": str(exc)}) + "\n").encode("utf-8"))
                except OSError:
                    pass
            finally:
                try:
                    conn.close()
                except OSError:
                    pass

    threading.Thread(target=serve, daemon=True).start()

    try:
        return app.exec()
    finally:
        engine._save_session_now()
        try:
            http_srv.shutdown()
            http_srv.server_close()
        except OSError:
            pass
        try:
            srv.close()
        except OSError:
            pass
        for p in (CTL_PATH, FRAME_PATH, FRAME_TMP):
            try:
                if p.exists():
                    p.unlink()
            except OSError:
                pass


if __name__ == "__main__":
    raise SystemExit(main())
