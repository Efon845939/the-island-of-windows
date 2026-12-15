# SPDX-License-Identifier: GPL-3.0-or-later
"""Persistent reactive settings store backed by config/main.xml schema + atomic JSON."""
from __future__ import annotations
import json
import os
from pathlib import Path
import tempfile
import threading
import xml.etree.ElementTree as ET
from PySide6.QtCore import QObject, Signal, Slot, QTimer
from PySide6.QtQml import QQmlPropertyMap

from .win_paths import CONFIG_XML, app_data_dir

_KCFG_NS = {"k": "http://www.kde.org/standards/kcfg/1.0"}


def parse_schema_defaults(xml_path: Path = CONFIG_XML) -> tuple[dict[str, object], dict[str, str]]:
    defaults: dict[str, object] = {}
    types: dict[str, str] = {}
    if not xml_path.is_file():
        return defaults, types
    tree = ET.parse(xml_path)
    for entry in tree.getroot().findall(".//k:entry", _KCFG_NS):
        name = entry.attrib.get("name", "").strip()
        kind = entry.attrib.get("type", "String").strip()
        if not name:
            continue
        node = entry.find("k:default", _KCFG_NS)
        raw = (node.text or "") if node is not None else ""
        types[name] = kind
        if kind == "Bool":
            defaults[name] = raw.strip().lower() == "true"
        elif kind == "Int":
            try:
                defaults[name] = int(raw.strip() or "0")
            except ValueError:
                defaults[name] = 0
        elif kind == "Double":
            try:
                defaults[name] = float(raw.strip() or "0.0")
            except ValueError:
                defaults[name] = 0.0
        else:
            defaults[name] = raw
    # Windows-friendly non-conflicting config defaults
    defaults["touchpadGesturesEnabled"] = False  # Never intercept Windows 3-finger Precision Touchpad gestures
    defaults.setdefault("winOpenHotkey", "Ctrl+Alt+Space")
    defaults.setdefault("winEmojiHotkey", "Ctrl+Alt+.")
    defaults.setdefault("autoStart", False)
    types.setdefault("winOpenHotkey", "String")
    types.setdefault("winEmojiHotkey", "String")
    types.setdefault("autoStart", "Bool")
    return defaults, types


def coerce_value(kind: str, val: object) -> object:
    if kind == "Bool":
        if isinstance(val, str):
            return val.strip().lower() in ("true", "1", "yes")
        return bool(val)
    if kind == "Int":
        try:
            return int(round(float(val)))
        except Exception:
            return 0
    if kind == "Double":
        try:
            return float(val)
        except Exception:
            return 0.0
    return "" if val is None else str(val)


class WinConfigStore(QObject):
    """Reactive configuration bridge exposed to QML as `winConfigStore` + `winCfg` map."""

    configChanged = Signal(str)

    def __init__(self, parent: QObject | None = None, settings_path: Path | None = None) -> None:
        super().__init__(parent)
        self._lock = threading.Lock()
        self.settings_path = settings_path or (app_data_dir() / "settings.json")
        self.defaults, self.types = parse_schema_defaults()
        self.prop_map = QQmlPropertyMap.create(self)
        self._values: dict[str, object] = dict(self.defaults)
        self._load_disk()
        for k, v in self._values.items():
            self.prop_map.insert(k, v)
        self.prop_map.valueChanged.connect(self._on_qml_map_changed)
        self._save_timer = QTimer(self)
        self._save_timer.setInterval(120)
        self._save_timer.setSingleShot(True)
        self._save_timer.timeout.connect(self.save_now)

    def _load_disk(self) -> None:
        if not self.settings_path.is_file():
            return
        try:
            raw = json.loads(self.settings_path.read_text(encoding="utf-8", errors="replace"))
            if isinstance(raw, dict):
                for k, v in raw.items():
                    if k in self.types:
                        self._values[k] = coerce_value(self.types[k], v)
                    else:
                        self._values[k] = v
        except Exception:
            pass

    def _on_qml_map_changed(self, key: str, value: object) -> None:
        coerced = coerce_value(self.types.get(key, "String"), value) if key in self.types else value
        with self._lock:
            if self._values.get(key) == coerced:
                return
            self._values[key] = coerced
        self.configChanged.emit(key)
        self._save_timer.start()

    @Slot(str, "QVariant", result="QVariant")
    def get(self, key: str, fallback: object = None) -> object:
        with self._lock:
            if key in self._values:
                return self._values[key]
        return fallback

    @Slot(str, "QVariant")
    def set(self, key: str, value: object) -> None:
        coerced = coerce_value(self.types.get(key, "String"), value) if key in self.types else value
        with self._lock:
            if self._values.get(key) == coerced:
                return
            self._values[key] = coerced
        self.prop_map.insert(key, coerced)
        self.configChanged.emit(key)
        self._save_timer.start()

    @Slot()
    def resetDefaults(self) -> None:
        with self._lock:
            self._values = dict(self.defaults)
        for k, v in self._values.items():
            self.prop_map.insert(k, v)
            self.configChanged.emit(k)
        self.save_now()

    @Slot()
    def save_now(self) -> None:
        with self._lock:
            snapshot = dict(self._values)
        self.settings_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix=".settings-", dir=self.settings_path.parent)
        os.close(fd)
        try:
            Path(tmp).write_text(json.dumps(snapshot, ensure_ascii=False, indent=2), encoding="utf-8")
            os.replace(tmp, self.settings_path)
        finally:
            if os.path.exists(tmp):
                try:
                    os.unlink(tmp)
                except OSError:
                    pass
