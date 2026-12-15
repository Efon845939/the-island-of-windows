# SPDX-License-Identifier: GPL-3.0-or-later
"""Build a standalone Windows distribution using PyInstaller."""
from __future__ import annotations

from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parent


def main() -> int:
    sep = ";" if sys.platform == "win32" else ":"
    datas = [
        f"{ROOT / 'ui'}{sep}ui",
        f"{ROOT / 'config'}{sep}config",
        f"{ROOT / 'images'}{sep}images",
        f"{ROOT / 'sounds'}{sep}sounds",
        f"{ROOT / 'backend'}{sep}backend",
    ]
    ico = ROOT / "images" / "island_icon.ico"
    cmd = [
        sys.executable,
        "-m",
        "PyInstaller",
        "--noconfirm",
        "--clean",
        "--windowed",
        "--name",
        "EfonDynamicIsland",
        "--collect-all",
        "PySide6",
        "--hidden-import",
        "psutil",
        "--hidden-import",
        "PIL",
        "--hidden-import",
        "backend.island_browser",
        "--hidden-import",
        "backend.web_preview",
        "--hidden-import",
        "backend.win_tools",
    ]
    if ico.is_file():
        cmd.extend(["--icon", str(ico)])
    for d in datas:
        cmd.extend(["--add-data", d])
    cmd.append(str(ROOT / "run_island.py"))
    print("Running:", " ".join(cmd))
    return subprocess.call(cmd, cwd=str(ROOT))


if __name__ == "__main__":
    raise SystemExit(main())
