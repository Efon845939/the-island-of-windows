# SPDX-License-Identifier: GPL-3.0-or-later
"""Entry point for The Island of Windows (PySide6 desktop widget + tray + hotkeys)."""
from __future__ import annotations

import contextlib
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import threading

ROOT_DIR = Path(__file__).resolve().parent
if str(ROOT_DIR) not in sys.path:
    sys.path.insert(0, str(ROOT_DIR))

from PySide6.QtCore import QByteArray, Qt, QTimer, QUrl
from PySide6.QtGui import QColor, QIcon, QPainter, QPixmap
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtWidgets import QApplication, QMenu, QSystemTrayIcon

from backend.win_config import WinConfigStore
from backend.win_hotkeys import WinHotkeyManager
from backend.win_native import PyLauncherBridge, register_win_qml_types
from backend.win_paths import IS_WINDOWS, ROOT_DIR as PATHS_ROOT, UI_DIR, cache_dir

if IS_WINDOWS:
    import winreg
else:
    winreg = None  # type: ignore[assignment]


def _make_tray_icon() -> QIcon:
    pm = QPixmap(64, 64)
    pm.fill(Qt.GlobalColor.transparent)
    p = QPainter(pm)
    p.setRenderHint(QPainter.RenderHint.Antialiasing)
    p.setBrush(QColor("#0a0a0d"))
    p.setPen(QColor("#55ffffff"))
    p.drawRoundedRect(4, 18, 56, 28, 14, 14)
    p.setBrush(QColor("#f0c36d"))
    p.setPen(Qt.PenStyle.NoPen)
    p.drawEllipse(14, 27, 10, 10)
    p.setBrush(QColor("#f5f5f7"))
    p.drawRoundedRect(30, 29, 20, 6, 3, 3)
    p.end()
    return QIcon(pm)


def _sync_autostart(enabled: bool) -> None:
    if not IS_WINDOWS or winreg is None:
        return
    key_path = r"Software\Microsoft\Windows\CurrentVersion\Run"
    with contextlib.suppress(OSError):
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, key_path, 0, winreg.KEY_SET_VALUE) as key:
            if enabled:
                if getattr(sys, "frozen", False):
                    cmd = f'"{sys.executable}"'
                else:
                    pyw = Path(sys.executable).with_name("pythonw.exe")
                    exe = str(pyw if pyw.is_file() else sys.executable)
                    cmd = f'"{exe}" "{Path(__file__).resolve()}"'
                winreg.SetValueEx(key, "EfonDynamicIsland", 0, winreg.REG_SZ, cmd)
            else:
                with contextlib.suppress(FileNotFoundError):
                    winreg.DeleteValue(key, "EfonDynamicIsland")


def _try_wake_existing(action: str = "toggle") -> bool:
    ctl_file = cache_dir() / "island_instance.json"
    if not ctl_file.is_file():
        return False
    try:
        info = json.loads(ctl_file.read_text(encoding="utf-8"))
        port = int(info.get("port") or 0)
        if port <= 0:
            return False
        with socket.create_connection(("127.0.0.1", port), timeout=0.4) as s:
            s.sendall((action + "\n").encode("utf-8"))
        return True
    except OSError:
        with contextlib.suppress(OSError):
            ctl_file.unlink(missing_ok=True)
        return False


def main() -> int:
    if len(sys.argv) > 1 and sys.argv[1] == "--island-browser":
        sys.argv = [sys.argv[0], *sys.argv[2:]]
        from backend.island_browser import main as browser_main

        return browser_main()
    if len(sys.argv) > 1 and sys.argv[1] == "--web-preview":
        sys.argv = [sys.argv[0], *sys.argv[2:]]
        from backend.web_preview import main as preview_main

        return preview_main()

    os.environ.setdefault("QT_ENABLE_HIGHDPI_SCALING", "1")
    with contextlib.suppress(Exception):
        from PySide6.QtWebEngineQuick import QtWebEngineQuick

        QtWebEngineQuick.initialize()

    if _try_wake_existing("toggle"):
        return 0

    app = QApplication(sys.argv)
    app.setApplicationName("Efon Dynamic Island")
    app.setOrganizationName("Efon")
    app.setQuitOnLastWindowClosed(False)
    tray_icon = _make_tray_icon()
    app.setWindowIcon(tray_icon)

    engine = QQmlApplicationEngine(app)
    cfg_store = WinConfigStore(parent=engine)
    engine.addImportPath(str(UI_DIR / "win_compat"))
    engine.rootContext().setContextProperty("winConfigStore", cfg_store)
    engine.rootContext().setContextProperty("winCfg", cfg_store.prop_map)
    _bridges = register_win_qml_types(engine)

    engine.load(QUrl.fromLocalFile(str(UI_DIR / "WinHost.qml")))
    if not engine.rootObjects():
        sys.stderr.write("Failed to load WinHost.qml\n")
        return 1

    host = engine.rootObjects()[0]

    # Single-instance IPC server
    ctl_file = cache_dir() / "island_instance.json"
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.bind(("127.0.0.1", 0))
    srv.listen(4)
    ctl_file.write_text(json.dumps({"port": srv.getsockname()[1], "pid": os.getpid()}), encoding="utf-8")

    def _handle_remote(cmd: str) -> None:
        if cmd == "settings":
            host.openSettings(0)
        elif cmd == "launcher":
            host.openLauncher()
        elif cmd == "emoji":
            host.openEmoji(-1, -1)
        elif cmd == "quit":
            app.quit()
        else:
            host.toggleIsland()

    def _ipc_loop() -> None:
        while True:
            try:
                conn, _ = srv.accept()
            except OSError:
                break
            with conn:
                cmd = conn.recv(256).decode("utf-8", "replace").strip()
                QTimer.singleShot(0, lambda c=cmd: _handle_remote(c))

    threading.Thread(target=_ipc_loop, daemon=True).start()

    # Global Windows hotkeys (strictly conflict-free: Ctrl+Alt+Space & Ctrl+Alt+.)
    hotkeys = WinHotkeyManager(
        on_open=lambda: QTimer.singleShot(0, lambda: (PyLauncherBridge.emit_open(), host.openLauncher())),
        on_emoji=lambda x, y: QTimer.singleShot(0, lambda cx=x, cy=y: (PyLauncherBridge.emit_emoji(cx, cy), host.openEmoji(cx, cy))),
    )
    app.installNativeEventFilter(hotkeys)
    hotkeys.register_defaults(
        str(cfg_store.get("winOpenHotkey", "Ctrl+Alt+Space") or "Ctrl+Alt+Space"),
        str(cfg_store.get("winEmojiHotkey", "Ctrl+Alt+.") or "Ctrl+Alt+."),
    )

    def _on_cfg_change(key: str) -> None:
        if key in ("winOpenHotkey", "winEmojiHotkey"):
            hotkeys.register_defaults(
                str(cfg_store.get("winOpenHotkey", "Ctrl+Alt+Space") or "Ctrl+Alt+Space"),
                str(cfg_store.get("winEmojiHotkey", "Ctrl+Alt+.") or "Ctrl+Alt+."),
            )
        elif key == "autoStart":
            _sync_autostart(bool(cfg_store.get("autoStart", False)))

    cfg_store.configChanged.connect(_on_cfg_change)

    # System tray icon + Windows menu
    tray = QSystemTrayIcon(tray_icon, app)
    tray.setToolTip("Efon Dynamic Island")
    menu = QMenu()
    act_toggle = menu.addAction("Adayı Aç / Kapat")
    act_toggle.triggered.connect(lambda: host.toggleIsland())
    act_launcher = menu.addAction("Uygulama Başlatıcı (Ctrl+Alt+Space)")
    act_launcher.triggered.connect(lambda: host.openLauncher())
    act_emoji = menu.addAction("Emoji & GIF Menüsü (Ctrl+Alt+.)")
    act_emoji.triggered.connect(lambda: host.openEmoji(-1, -1))
    act_ai = menu.addAction("Yapay Zeka & Tarayıcı")
    act_ai.triggered.connect(lambda: host.openTab(5))
    menu.addSeparator()
    act_settings = menu.addAction("Ayarlar")
    act_settings.triggered.connect(lambda: host.openSettings(0))
    act_restart = menu.addAction("Yeniden Başlat")

    def _restart() -> None:
        hotkeys.unregister_all()
        with contextlib.suppress(OSError):
            srv.close()
            ctl_file.unlink(missing_ok=True)
        args = [sys.executable] if getattr(sys, "frozen", False) else [sys.executable, str(Path(__file__).resolve())]
        subprocess.Popen(args)
        app.quit()

    act_restart.triggered.connect(_restart)
    menu.addSeparator()
    act_quit = menu.addAction("Çıkış")
    act_quit.triggered.connect(app.quit)
    tray.setContextMenu(menu)
    tray.activated.connect(lambda reason: host.toggleIsland() if reason == QSystemTrayIcon.ActivationReason.Trigger else None)
    tray.show()

    try:
        return app.exec()
    finally:
        hotkeys.unregister_all()
        cfg_store.save_now()
        with contextlib.suppress(OSError):
            srv.close()
            ctl_file.unlink(missing_ok=True)


if __name__ == "__main__":
    raise SystemExit(main())
