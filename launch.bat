@echo off
setlocal
cd /d "%~dp0"

where python >nul 2>&1
if errorlevel 1 (
    echo Python 3.11+ bulunamadi. Lutfen python.org uzerinden Python kurun veya built-in .exe paketini kullanin.
    pause
    exit /b 1
)

if not exist ".venv\Scripts\python.exe" (
    echo [1/2] Sanal ortam olusturuluyor...
    python -m venv .venv
)

".venv\Scripts\python.exe" -c "import PySide6, psutil" >nul 2>&1
if errorlevel 1 (
    echo [2/2] Gerekli paketler kuruluyor ^(PySide6, psutil, Pillow^)...
    ".venv\Scripts\python.exe" -m pip install --upgrade pip
    ".venv\Scripts\python.exe" -m pip install -r requirements.txt
)

if exist ".venv\Scripts\pythonw.exe" (
    start "" ".venv\Scripts\pythonw.exe" run_island.py
) else (
    start "" ".venv\Scripts\python.exe" run_island.py
)
