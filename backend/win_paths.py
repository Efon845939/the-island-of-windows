# SPDX-License-Identifier: GPL-3.0-or-later
"""Cross-platform path and subprocess helpers for The Island of Windows."""
from __future__ import annotations
import os
from pathlib import Path
import shutil
import sys

IS_WINDOWS = sys.platform == "win32"
CREATE_NO_WINDOW = 0x08000000 if IS_WINDOWS else 0
ROOT_DIR = Path(sys._MEIPASS) if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS") else Path(__file__).resolve().parents[1]
UI_DIR = ROOT_DIR / "ui"
ASSETS_DIR = ROOT_DIR / "images"
SOUNDS_DIR = ROOT_DIR / "sounds"
CONFIG_XML = ROOT_DIR / "config" / "main.xml"


def app_data_dir() -> Path:
    if IS_WINDOWS:
        base = Path(os.environ.get("LOCALAPPDATA") or (Path.home() / "AppData/Local"))
        p = base / "EfonDynamicIsland"
    else:
        base = Path(os.environ.get("XDG_DATA_HOME") or (Path.home() / ".local/share"))
        p = base / "efon-island-win"
    p.mkdir(parents=True, exist_ok=True)
    return p


def cache_dir() -> Path:
    if IS_WINDOWS:
        p = app_data_dir() / "cache"
    else:
        base = Path(os.environ.get("XDG_CACHE_HOME") or (Path.home() / ".cache"))
        p = base / "efon-island-win"
    p.mkdir(parents=True, exist_ok=True)
    return p


def state_dir() -> Path:
    p = app_data_dir() / "state"
    p.mkdir(parents=True, exist_ok=True)
    return p


def pictures_dir() -> Path:
    for cand in (Path.home() / "Pictures" / "Screenshots", Path.home() / "Pictures", Path.home() / "Resimler"):
        if cand.exists():
            return cand
    p = Path.home() / "Pictures" / "Screenshots"
    p.mkdir(parents=True, exist_ok=True)
    return p


def notes_dir() -> Path:
    for cand in (Path.home() / "Documents" / "Meeting Notes", Path.home() / "Documents", Path.home() / "Belgeler"):
        if cand.exists():
            out = cand if cand.name == "Meeting Notes" else (cand / "Meeting Notes")
            out.mkdir(parents=True, exist_ok=True)
            return out
    p = Path.home() / "Documents" / "Meeting Notes"
    p.mkdir(parents=True, exist_ok=True)
    return p


def recordings_dir() -> Path:
    for cand in (Path.home() / "Videos" / "Island Captures", Path.home() / "Videos"):
        if cand.exists():
            out = cand if cand.name == "Island Captures" else (cand / "Island Captures")
            out.mkdir(parents=True, exist_ok=True)
            return out
    p = state_dir() / "recordings"
    p.mkdir(parents=True, exist_ok=True)
    return p


def resolve_bin(name: str) -> str:
    if os.path.isabs(name) and os.access(name, os.X_OK):
        return name
    found = shutil.which(os.path.basename(name))
    if found:
        return found
    if IS_WINDOWS:
        for ext in (".exe", ".cmd", ".bat"):
            cand = shutil.which(os.path.basename(name) + ext)
            if cand:
                return cand
    return name
