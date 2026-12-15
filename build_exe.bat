@echo off
setlocal
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" python -m venv .venv
".venv\Scripts\python.exe" -m pip install -r requirements.txt pyinstaller
".venv\Scripts\python.exe" build_exe.py
echo Paket olusturuldu: dist\EfonDynamicIsland\EfonDynamicIsland.exe
pause
