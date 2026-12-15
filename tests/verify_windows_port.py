# SPDX-License-Identifier: GPL-3.0-or-later
"""End-to-end verification suite for The Island of Windows (backend unit + offscreen Qt6 QML)."""
from __future__ import annotations

import json
import os
from pathlib import Path
import py_compile
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QSG_RENDER_LOOP", "basic")
os.environ.setdefault("QT_QUICK_BACKEND", "software")

ARTIFACT_DIR = Path("/home/efon/.gemini/antigravity/brain/14e32f1d-31e7-4762-88d5-5ea3fe2a950a")


def test_python_compile() -> None:
    targets = list((ROOT / "backend").glob("*.py")) + [ROOT / "run_island.py", ROOT / "build_exe.py", Path(__file__)]
    for path in targets:
        py_compile.compile(str(path), doraise=True)
    print(f"[PASS] py_compile verified {len(targets)} Python files.")


def test_backend_modules() -> None:
    from PySide6.QtCore import QRectF
    from PySide6.QtWidgets import QApplication
    app_ref = QApplication.instance()
    from backend.win_config import WinConfigStore, parse_schema_defaults
    from backend.win_context import classify_windows_meeting
    from backend.win_files_web import _validate_public_url, assistant_exec, file_apply, file_tool
    from backend.win_glass import rounded_qregion
    from backend.win_hotkeys import WinHotkeyManager, is_windows_reserved_hotkey, parse_hotkey
    from backend.win_media_prayer import cc_widgets_status, emoji_picker_action, prayer_status
    from backend.win_resource_guard import WinResourceGuard
    from backend import win_tools

    defaults, types = parse_schema_defaults()
    assert len(defaults) > 50 and "glassEnabled" in defaults and types["compactHeight"] == "Int"

    with tempfile.TemporaryDirectory() as tmp:
        cfg_file = Path(tmp) / "settings.json"
        store = WinConfigStore(parent=app_ref, settings_path=cfg_file)
        assert store.get("winOpenHotkey") == "Ctrl+Alt+Space"
        assert store.get("touchpadGesturesEnabled") is False
        store.set("userName", "ErenTest")
        store.save_now()
        store2 = WinConfigStore(parent=app_ref, settings_path=cfg_file)
        assert store2.get("userName") == "ErenTest"
        store2.resetDefaults()
        assert store2.get("userName") == defaults["userName"]
        store.deleteLater()
        store2.deleteLater()

        # Region mask
        reg = rounded_qregion(QRectF(0, 0, 220, 36), 18.0)
        assert not reg.isEmpty()

        # Hotkeys + Windows conflict safety
        hk1 = parse_hotkey("Ctrl+Alt+Space")
        hk2 = parse_hotkey("Ctrl+Alt+.")
        assert hk1 is not None and hk1[1] == 0x20
        assert hk2 is not None and hk2[1] == 0xBE
        assert is_windows_reserved_hotkey("Ctrl+Alt+Space") is False
        assert is_windows_reserved_hotkey("Ctrl+Alt+.") is False
        for bad_hk in ("Alt+Space", "Ctrl+Alt+Tab", "Alt+Tab", "Ctrl+Space", "Win+.", "Win+Tab", "Meta+V", "Alt+F4"):
            assert is_windows_reserved_hotkey(bad_hk) is True, f"Reserved hotkey not rejected: {bad_hk}"
        hm = WinHotkeyManager(on_open=lambda: None, on_emoji=lambda x, y: None)
        hm.register_defaults()
        hm.unregister_all()

        # Meeting classification (must exclude YouTube Shorts / Twitch, detect Google Meet)
        yt_shorts = [{"hwnd": 1, "pid": 100, "exe": "chrome", "title": "(1) Funny Cat Shorts - YouTube - Google Chrome", "active": True}]
        assert classify_windows_meeting(yt_shorts, 1)["meetingWindow"] is False
        meet_win = [{"hwnd": 2, "pid": 200, "exe": "msedge", "title": "Meet - abc-defg-hij - Microsoft Edge", "active": True}]
        mres = classify_windows_meeting(meet_win, 2)
        assert mres["meetingWindow"] is True and mres["meetingApp"] == "Google Meet"

        # Resource guard thermal threshold (>= 97C alert) + freeze & unfreeze
        rg = WinResourceGuard(Path(tmp) / "rg.json")
        ev95 = rg.evaluate(
            mem={"ramTotalMb": 16384, "ramAvailMb": 8000, "ramUsedPercent": 51},
            thermals={"cpuTemp": 95.0, "gpuTemp": 95.0, "maxTemp": 95.0},
            procs=[{"pid": 99999, "name": "heavy.exe", "rssMb": 1200.0}],
            max_temp_c=97,
        )
        assert ev95["alert"] is False
        ev98 = rg.evaluate(
            mem={"ramTotalMb": 16384, "ramAvailMb": 800, "ramUsedPercent": 95},
            thermals={"cpuTemp": 98.0, "gpuTemp": 85.0, "maxTemp": 98.0},
            procs=[{"pid": 99999, "name": "heavy.exe", "rssMb": 4200.0}],
            max_temp_c=97,
        )
        assert ev98["alert"] is True and len(ev98["pausedPids"]) == 1
        assert rg.resume_pid(99999) is True and len(rg.frozen) == 0

        # File sandbox (inside HOME)
        sandbox_dir = Path.home() / ".cache" / "_win_island_test_sandbox"
        # Note hidden dirs like .cache are blocked, use visible subdir under Pictures/tmp or patch HOME for test
        import backend.win_files_web as wfw
        orig_home = wfw.HOME
        wfw.HOME = Path(tmp)
        try:
            vis = Path(tmp) / "Projects"
            vis.mkdir()
            sample = vis / "notes.txt"
            sample.write_text("hello world\n", encoding="utf-8")
            secret = vis / ".env"
            secret.write_text("SECRET=123", encoding="utf-8")
            roots = [str(vis)]
            rd = file_tool(json.dumps({"tool": "read", "path": "notes.txt", "roots": roots}))
            assert "hello world" in rd["content"]
            for bad_name in (".env", "id_rsa", "passwords.txt", "../outside.txt"):
                try:
                    file_tool(json.dumps({"tool": "read", "path": bad_name, "roots": roots}))
                    raise AssertionError(f"Expected secret/escape block for {bad_name}")
                except ValueError:
                    pass
            prep = file_tool(json.dumps({"tool": "prepare", "path": "notes.txt", "oldText": "world", "newText": "windows", "roots": roots}))
            app_res = file_apply(json.dumps({"path": "notes.txt", "oldText": "world", "newText": "windows", "sha256": prep["sha256"], "roots": roots}))
            assert app_res["applied"] is True and "hello windows" in sample.read_text(encoding="utf-8")
        finally:
            wfw.HOME = orig_home

        # Public URL validator
        for bad_u in ("http://127.0.0.1:8080/", "http://localhost/admin", "file:///etc/passwd", "http://192.168.1.1"):
            try:
                _validate_public_url(bad_u)
                raise AssertionError(f"Expected private URL block for {bad_u}")
            except ValueError:
                pass

        # Exec blocklist + safe execution
        try:
            assistant_exec(json.dumps({"command": "format C: /y"}))
            raise AssertionError("Expected destructive command block")
        except ValueError:
            pass
        ok_exec = assistant_exec(json.dumps({"command": "echo win_ok"}))
        assert ok_exec["exitCode"] == 0 and "win_ok" in ok_exec["stdout"]

        # GIF89a animated emoji reaction
        gdir = emoji_picker_action("prepare_dir", "{}")["dir"]
        assert Path(gdir).is_dir()
        gif_res = emoji_picker_action("copy_gif", json.dumps({"id": "party", "accent": "#f0c36d"}))
        gif_file = Path(gdir) / "reaction_party.gif"
        raw_gif = gif_file.read_bytes()
        assert raw_gif.startswith(b"GIF89a") and raw_gif.endswith(b"\x3b") and gif_res["message"]

        # Prayer offline astronomical calc + CC widgets + browser compute_render_size
        pr = prayer_status(json.dumps({"offlineOnly": True, "statePath": str(Path(tmp) / "p.json"), "cachePath": str(Path(tmp) / "pc.json")}))
        assert pr["ok"] is True and len(pr["schedule"]) == 6
        cc = cc_widgets_status({})
        assert "claude_5h" in cc["services"] and "ollama" in cc["services"]

        from backend.island_browser import _compute_render_size
        rw, rh = _compute_render_size(646, 486)
        assert rw >= 920 and rh >= 420

        # Unified win_tools dispatch smoke test
        for kind in ("system", "processes", "ports", "downloads", "power", "toggles", "display_modes", "resource_guard", "privacy", "meeting", "clipboard"):
            res = win_tools.dispatch("read", kind, "")
            assert res["kind"] == kind

    print("[PASS] All backend unit tests passed.")


def test_qml_offscreen_ui() -> None:
    from PySide6.QtCore import QCoreApplication, QEventLoop, QtMsgType, QTimer, QUrl, qInstallMessageHandler
    from PySide6.QtQml import QQmlApplicationEngine
    from PySide6.QtWidgets import QApplication
    from backend.win_config import WinConfigStore
    from backend.win_native import register_win_qml_types
    from backend.win_paths import UI_DIR

    messages: list[str] = []
    fatal_qml: list[str] = []

    def msg_handler(mode, context, text):
        s = str(text)
        messages.append(s)
        low = s.lower()
        # Filter expected non-fatal QtWebEngine / offscreen fontconfig messages, flag real QML errors
        if "WinHost.qml" in s or "file://" in s or any(
            err in s for err in ("ReferenceError", "TypeError", "SyntaxError", "is not a type", "is not installed", "Cannot assign to non-existent", "Binding loop detected")
        ):
            if "Binding loop detected" not in s:  # Log fatal QML runtime/compile errors strictly
                fatal_qml.append(s)
            elif "WinPillWindow" in s or "WinHost" in s:
                fatal_qml.append(s)

    old_handler = qInstallMessageHandler(msg_handler)
    app = QApplication.instance() or QApplication(sys.argv)
    tmp_dir = tempfile.TemporaryDirectory()
    try:
        engine = QQmlApplicationEngine()
        cfg = WinConfigStore(parent=engine, settings_path=Path(tmp_dir.name) / "ui_settings.json")
        engine.addImportPath(str(UI_DIR / "win_compat"))
        engine.rootContext().setContextProperty("winConfigStore", cfg)
        engine.rootContext().setContextProperty("winCfg", cfg.prop_map)
        _bridges = register_win_qml_types(engine)

        engine.load(QUrl.fromLocalFile(str(UI_DIR / "WinHost.qml")))
        roots = engine.rootObjects()
        assert roots, f"WinHost.qml failed to load! Messages: {messages}"
        host = roots[0]

        def pump(ms: int) -> None:
            loop = QEventLoop()
            QTimer.singleShot(ms, loop.quit)
            loop.exec()

        def run_ui_sequence() -> None:
            pump(300)
            pill_wins = [w for w in app.topLevelWindows() if w.title() == "Efon Dynamic Island Pill"]
            assert pill_wins, "WinPillWindow not created"
            pill_win = pill_wins[0]
            pill_win.grabWindow().save(str(ARTIFACT_DIR / "verify_win_pill.png"))

            main_root = host.property("mainRoot")
            assert main_root is not None, "main_root is None! QML messages:\n" + "\n".join(messages)
            host.openIsland()
            pump(420)
            assert bool(main_root.property("islandVisible")) is True, "Island window did not become visible"

            wins = [w for w in app.topLevelWindows() if w.title() == "Efon Dynamic Island" and w.isVisible()]
            assert wins, "No visible Efon Dynamic Island top-level window"
            win_island = wins[0]
            win_island.grabWindow().save(str(ARTIFACT_DIR / "verify_win_home.png"))

            host.openTab(5)
            pump(340)
            win_island.grabWindow().save(str(ARTIFACT_DIR / "verify_win_ai.png"))

            for tab_id in (0, 1, 2, 3, 4, 6, 8, 9, 10):
                host.openTab(tab_id)
                pump(260)

            host.openSettings(0)
            pump(220)
            settings_wins = [w for w in app.topLevelWindows() if w.title().startswith("Efon Dynamic Island ·") and w.isVisible()]
            assert settings_wins, "Settings window did not become visible"
            settings_win = settings_wins[0]
            settings_win.grabWindow().save(str(ARTIFACT_DIR / "verify_win_settings.png"))

            host.closeIsland()
            pump(180)
            host.openEmoji(480, 320)
            pump(280)
            emoji_wins = [w for w in app.topLevelWindows() if w.isVisible() and w != pill_win and w != settings_win and w != win_island]
            if emoji_wins:
                emoji_wins[-1].grabWindow().save(str(ARTIFACT_DIR / "verify_win_emoji.png"))

            assert not fatal_qml, "QML errors detected:\n" + "\n".join(fatal_qml)
            print("[PASS] Offscreen QML verification passed with 0 fatal QML errors/warnings and captured screenshots.")
            app.quit()

        err_box: list[BaseException] = []

        def _guarded() -> None:
            try:
                run_ui_sequence()
            except BaseException as exc:
                err_box.append(exc)
                app.quit()

        QTimer.singleShot(20, _guarded)
        app.exec()
        if err_box:
            raise err_box[0]
        del _bridges
        app.processEvents()
    finally:
        qInstallMessageHandler(old_handler)
        tmp_dir.cleanup()


def main() -> int:
    from PySide6.QtWidgets import QApplication
    app = QApplication.instance() or QApplication(sys.argv)
    test_python_compile()
    test_backend_modules()
    test_qml_offscreen_ui()
    print("[ALL PASS] The Island of Windows verified successfully.")
    sys.stdout.flush()
    os._exit(0)


if __name__ == "__main__":
    raise SystemExit(main())
