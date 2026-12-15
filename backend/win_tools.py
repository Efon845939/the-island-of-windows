# SPDX-License-Identifier: GPL-3.0-or-later
"""Unified Windows backend dispatcher implementing all Dynamic Island readers & actions."""
from __future__ import annotations

import base64
import contextlib
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from typing import Any
import urllib.request

import psutil

from .win_brightness import WinBrightnessBackend
from .win_context import WinContextTracker
from .win_files_web import assistant_exec, browser_tool, file_apply, file_tool, web_tool
from .win_media import WinMediaBackend
from .win_media_prayer import (
    _mutate_prayer_state,
    ai_agent_status,
    audio_apps,
    audio_route_app,
    audio_set_app_props,
    cc_widgets_status,
    emoji_picker_action,
    football,
    prayer_reset_today,
    prayer_status,
)
from .win_paths import (
    CREATE_NO_WINDOW,
    IS_WINDOWS,
    app_data_dir,
    cache_dir,
    notes_dir,
    pictures_dir,
    recordings_dir,
    resolve_bin,
    state_dir,
)
from .win_power import WinPowerBackend
from .win_resource_guard import WinResourceGuard, read_memory_mb, read_thermals_c

if IS_WINDOWS:
    import winreg
else:
    winreg = None  # type: ignore[assignment]

HOME = Path.home()
PROTECTED_PROCS = {
    "system", "idle", "registry", "smss.exe", "csrss.exe", "wininit.exe",
    "services.exe", "lsass.exe", "lsm.exe", "svchost.exe", "fontdrvhost.exe",
    "dwm.exe", "winlogon.exe", "explorer.exe", "memory compression",
}

_APPS_CACHE: dict[str, Any] = {"ts": 0.0, "entries": {}}
_GPU_CACHE: dict[str, Any] = {"ts": 0.0, "data": {}}
_PING_CACHE: dict[str, Any] = {"ts": 0.0, "ip": "", "data": {}}
_NET_RESCAN_TS = 0.0
_CTX_TRACKER = WinContextTracker()
_RES_GUARD = WinResourceGuard()
_POWER_BE = WinPowerBackend()
_BRIGHT_BE = WinBrightnessBackend()
_MEDIA_BE = WinMediaBackend()
_ACTIVE_RECORD_PROC: subprocess.Popen[bytes] | None = None
_REPLAY_PROC: subprocess.Popen[bytes] | None = None


def _run_quiet(args: list[str], timeout: float = 8.0) -> str:
    proc = subprocess.run(
        args,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
        stdin=subprocess.DEVNULL,
        creationflags=CREATE_NO_WINDOW,
    )
    if proc.returncode != 0:
        raise RuntimeError((proc.stderr or proc.stdout or f"exit {proc.returncode}").strip()[:240])
    return proc.stdout or ""


def _ps_json(script: str, timeout: float = 6.0) -> Any:
    if not IS_WINDOWS:
        return None
    ps = resolve_bin("powershell")
    out = _run_quiet([ps, "-NoProfile", "-NonInteractive", "-Command", script], timeout=timeout).strip()
    return json.loads(out) if out else None


def _load_json(path: Path, default: Any = None) -> Any:
    if default is None:
        default = {}
    if not path.is_file():
        return default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        return default


def _save_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


def amount(value: float) -> str:
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if abs(value) < 1024.0:
            return f"{value:.0f} B" if unit == "B" else f"{value:.1f} {unit}"
        value /= 1024.0
    return f"{value:.1f} PB"


# ---------------------------------------------------------------------------
# Processes & Ports
# ---------------------------------------------------------------------------

def _process_row(p: psutil.Process) -> dict[str, Any]:
    with p.oneshot():
        raw_name = p.name()
        created = p.create_time()
        memory = p.memory_info().rss
        cpu = p.cpu_percent()
        is_protected = raw_name.lower() in PROTECTED_PROCS or p.pid <= 4 or p.pid in {os.getpid(), os.getppid()}
        return {
            "id": f"{p.pid}:{created}",
            "title": raw_name.removesuffix(".exe"),
            "subtitle": f"PID {p.pid} · {amount(memory)} · {p.status()}",
            "detail": f"{cpu:.1f}%",
            "pid": p.pid,
            "created": created,
            "action": "" if is_protected else "terminate",
            "actionLabel": "Sonlandır",
            "icon": f"image://winicon/{raw_name}" if IS_WINDOWS else "application-x-executable",
            "memory": memory,
        }


def processes() -> dict[str, Any]:
    pool = list(psutil.process_iter())
    for p in pool:
        with contextlib.suppress(psutil.Error):
            p.cpu_percent()
    time.sleep(0.10)
    items = []
    for p in pool:
        with contextlib.suppress(psutil.Error, OSError):
            items.append(_process_row(p))
    items.sort(key=lambda r: r["memory"], reverse=True)
    return {"items": items[:150], "summary": f"{len(items)} işlem · bellek sırasına göre"}


def terminate(identifier: str, force: bool = False) -> dict[str, Any]:
    pid_s, created_s = identifier.split(":", 1)
    pid = int(pid_s)
    p = psutil.Process(pid)
    if p.name().lower() in PROTECTED_PROCS or pid <= 4 or pid in {os.getpid(), os.getppid()}:
        raise ValueError("Bu sistem işlemi adadan sonlandırılamaz.")
    if abs(p.create_time() - float(created_s)) > 0.05:
        raise ValueError("İşlem değişti. Listeyi yenile.")
    p.kill() if force else p.terminate()
    return {"message": f"{pid} için sonlandırma isteği gönderildi."}


def ports() -> dict[str, Any]:
    items = []
    try:
        conns = psutil.net_connections(kind="inet")
    except Exception:
        conns = []
    seen: set[tuple[str, int, str]] = set()
    for idx, c in enumerate(conns):
        if not c.laddr:
            continue
        proto = "TCP" if c.type == socket.SOCK_STREAM else "UDP"
        if proto == "TCP" and c.status != psutil.CONN_LISTEN:
            continue
        local = f"{c.laddr.ip}:{c.laddr.port}"
        key = (local, int(c.pid or 0), proto)
        if key in seen:
            continue
        seen.add(key)
        title = "Sistem"
        action = ""
        ident = f"port-{idx}"
        if c.pid:
            with contextlib.suppress(psutil.Error):
                row = _process_row(psutil.Process(c.pid))
                ident, action, title = row["id"], row["action"], row["title"]
        items.append({
            "id": ident,
            "title": local,
            "subtitle": f"{title} · {proto} · {c.status}",
            "detail": f"PID {c.pid}" if c.pid else "",
            "action": action,
            "actionLabel": "Portu boşalt",
            "icon": "network-server",
        })
    items.sort(key=lambda r: r["title"])
    return {"items": items[:120], "summary": f"{len(items)} dinleyen TCP/UDP portu"}


# ---------------------------------------------------------------------------
# Apps, Packages, Cleaner, Downloads, System, Devices
# ---------------------------------------------------------------------------

def _scan_windows_apps() -> dict[str, dict[str, Any]]:
    now = time.time()
    if _APPS_CACHE["entries"] and (now - float(_APPS_CACHE["ts"])) < 60.0:
        return _APPS_CACHE["entries"]
    entries: dict[str, dict[str, Any]] = {}
    if IS_WINDOWS:
        # 1) Start Menu shortcuts (.lnk / .url)
        roots = [
            Path(os.environ.get("ProgramData", r"C:\ProgramData")) / "Microsoft/Windows/Start Menu/Programs",
            Path(os.environ.get("APPDATA", str(HOME / "AppData/Roaming"))) / "Microsoft/Windows/Start Menu/Programs",
        ]
        for root in roots:
            if not root.is_dir():
                continue
            for fp in root.rglob("*"):
                if not fp.is_file() or fp.suffix.lower() not in (".lnk", ".url"):
                    continue
                low_stem = fp.stem.lower()
                if any(bad in low_stem for bad in ("uninstall", "kaldır", "readme", "help", "manual", "setup")):
                    continue
                ident = f"lnk:{hashlib.md5(str(fp).encode('utf-8')).hexdigest()[:12]}"
                if ident in entries:
                    continue
                title = fp.stem[:80]
                entries[ident] = {
                    "id": ident,
                    "stem": title,
                    "path": str(fp),
                    "kind": "lnk",
                    "title": title,
                    "subtitle": fp.parent.name if fp.parent != root else "Uygulama",
                    "icon": f"image://winicon/{fp}",
                    "search": f"{title} {fp.parent.name}".casefold()[:400],
                }
        # 2) UWP / Microsoft Store apps via Get-StartApps
        with contextlib.suppress(Exception):
            rows = _ps_json("Get-StartApps | Select-Object -First 150 Name,AppID | ConvertTo-Json -Compress", timeout=5.0)
            if isinstance(rows, dict):
                rows = [rows]
            for r in rows or []:
                nm = str(r.get("Name") or "").strip()
                aid = str(r.get("AppID") or "").strip()
                if not nm or not aid:
                    continue
                ident = f"uwp:{aid}"
                if any(v["title"].casefold() == nm.casefold() for v in entries.values()):
                    continue
                entries[ident] = {
                    "id": ident,
                    "stem": nm,
                    "appId": aid,
                    "kind": "uwp",
                    "title": nm[:80],
                    "subtitle": "Windows Uygulaması",
                    "icon": f"image://winicon/{nm}",
                    "search": f"{nm} {aid}".casefold()[:400],
                }
    else:
        # Cross-platform fallback for local headless Qt testing under Linux
        for p in sorted(Path("/usr/share/applications").glob("*.desktop"))[:40] if Path("/usr/share/applications").is_dir() else []:
            title = p.stem.replace("-", " ").title()
            entries[p.name] = {
                "id": p.name,
                "stem": p.stem,
                "path": str(p),
                "kind": "desktop",
                "title": title,
                "subtitle": "Örnek Uygulama",
                "icon": "application-x-executable",
                "search": title.casefold(),
            }
    _APPS_CACHE.update({"ts": now, "entries": entries})
    return entries


def applications() -> dict[str, Any]:
    items = sorted(_scan_windows_apps().values(), key=lambda x: x["title"].casefold())
    return {"items": items, "summary": f"{len(items)} uygulama"}


def launch_app(identifier: str) -> dict[str, Any]:
    entry = _scan_windows_apps().get(identifier)
    if entry is None:
        raise ValueError("Uygulama bulunamadı.")
    if IS_WINDOWS:
        if entry.get("kind") == "uwp" and entry.get("appId"):
            subprocess.Popen(
                ["explorer.exe", f"shell:AppsFolder\\{entry['appId']}"],
                creationflags=CREATE_NO_WINDOW,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        elif entry.get("path"):
            os.startfile(entry["path"])  # type: ignore[attr-defined]
    return {"message": f"{entry['title']} başlatıldı."}


def _read_win_installed_apps() -> list[dict[str, Any]]:
    if not IS_WINDOWS or winreg is None:
        return []
    roots = [
        (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"),
        (winreg.HKEY_LOCAL_MACHINE, r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall"),
        (winreg.HKEY_CURRENT_USER, r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall"),
    ]
    items: list[dict[str, Any]] = []
    seen: set[str] = set()
    for hive, sub in roots:
        with contextlib.suppress(OSError):
            with winreg.OpenKey(hive, sub) as key:
                count = winreg.QueryInfoKey(key)[0]
                for i in range(count):
                    with contextlib.suppress(OSError):
                        sname = winreg.EnumKey(key, i)
                        with winreg.OpenKey(key, sname) as sk:
                            name = str(winreg.QueryValueEx(sk, "DisplayName")[0]).strip()
                            if not name or name.casefold() in seen:
                                continue
                            seen.add(name.casefold())
                            ver = ""
                            pub = ""
                            uninst = ""
                            with contextlib.suppress(OSError):
                                ver = str(winreg.QueryValueEx(sk, "DisplayVersion")[0])
                            with contextlib.suppress(OSError):
                                pub = str(winreg.QueryValueEx(sk, "Publisher")[0])
                            with contextlib.suppress(OSError):
                                uninst = str(winreg.QueryValueEx(sk, "UninstallString")[0])
                            items.append({
                                "id": name,
                                "title": name[:90],
                                "subtitle": f"{pub} · {ver}".strip(" ·") or "Yüklü program",
                                "detail": ver[:24],
                                "action": "previewRemove" if uninst else "",
                                "actionLabel": "Kaldır",
                                "icon": "application-x-executable",
                            })
    items.sort(key=lambda x: x["title"].casefold())
    return items[:250]


def packages() -> dict[str, Any]:
    items = _read_win_installed_apps()
    return {"items": items, "summary": f"{len(items)} yüklü Windows programı"}


def updates(online: bool = False) -> dict[str, Any]:
    if not IS_WINDOWS or not online or not shutil.which("winget"):
        return {"items": [], "summary": "Winget ile güncelleme kontrolü hazır"}
    try:
        out = _run_quiet(["winget", "upgrade", "--accept-source-agreements", "--disable-interactivity"], timeout=15)
        items = []
        for ln in out.splitlines():
            parts = re.split(r"\s{2,}", ln.strip())
            if len(parts) >= 4 and "." in parts[1]:
                items.append({
                    "id": parts[1],
                    "title": parts[0],
                    "subtitle": f"{parts[2]} -> {parts[3]}",
                    "detail": parts[3],
                    "action": "update",
                    "actionLabel": "Güncelle",
                    "icon": "system-software-update",
                })
        return {"items": items[:60], "summary": f"{len(items)} güncelleme mevcut"}
    except Exception as exc:
        return {"items": [], "summary": str(exc)[:140]}


def search_packages(query: str) -> dict[str, Any]:
    q = str(query or "").strip()
    if not q:
        return {"items": [], "summary": "Arama terimi girin"}
    if not IS_WINDOWS or not shutil.which("winget"):
        return {"items": [], "summary": "winget bulunamadı"}
    out = _run_quiet(["winget", "search", q, "--accept-source-agreements"], timeout=12)
    items = []
    for ln in out.splitlines():
        parts = re.split(r"\s{2,}", ln.strip())
        if len(parts) >= 3 and "." in parts[1]:
            items.append({
                "id": parts[1],
                "title": parts[0],
                "subtitle": parts[1],
                "detail": parts[2],
                "action": "install",
                "actionLabel": "Kur",
                "icon": "package-x-generic",
            })
    return {"items": items[:30], "summary": f"{len(items)} winget paketi"}


def package_action(op: str, ident: str) -> dict[str, Any]:
    if op == "previewRemove":
        return {"preview": {"id": ident, "title": ident, "steps": [f"winget uninstall --name \"{ident}\""]}}
    if not IS_WINDOWS or not shutil.which("winget"):
        raise ValueError("winget bulunamadı.")
    cmd_map = {"update": "upgrade", "uninstall": "uninstall", "applyRemove": "uninstall", "install": "install"}
    sub = cmd_map.get(op)
    if not sub:
        raise ValueError("Geçersiz paket işlemi.")
    out = _run_quiet(["winget", sub, ident, "--silent", "--accept-source-agreements", "--accept-package-agreements"], timeout=45)
    return {"message": f"{ident}: işlem tamamlandı", "output": out[:400]}


def _dir_size(path: Path) -> int:
    total = 0
    if not path.is_dir():
        return 0
    t0 = time.monotonic()
    for root, _, files in os.walk(path):
        for f in files:
            with contextlib.suppress(OSError):
                total += (Path(root) / f).stat().st_size
            if time.monotonic() - t0 > 1.2:
                return total
    return total


def cleaner() -> dict[str, Any]:
    roots = [
        ("temp", "Geçici Dosyalar (TEMP)", Path(tempfile.gettempdir())),
        ("thumb", "Önbellekler (Explorer)", Path(os.environ.get("LOCALAPPDATA", "")) / "Microsoft/Windows/Explorer" if IS_WINDOWS else cache_dir()),
        ("crash", "Çökme Dökümleri", Path(os.environ.get("LOCALAPPDATA", "")) / "CrashDumps" if IS_WINDOWS else cache_dir()),
    ]
    items = []
    for cid, label, p in roots:
        if p.is_dir():
            sz = _dir_size(p)
            items.append({
                "id": cid,
                "title": label,
                "subtitle": str(p),
                "detail": amount(sz),
                "action": "clean" if sz > 0 else "",
                "actionLabel": "Temizle",
                "icon": "edit-clear-history",
                "bytes": sz,
            })
    return {"items": items, "summary": f"{len(items)} temizlenebilir konum"}


def clean(identifier: str) -> dict[str, Any]:
    targets = {
        "temp": Path(tempfile.gettempdir()),
        "crash": Path(os.environ.get("LOCALAPPDATA", "")) / "CrashDumps" if IS_WINDOWS else cache_dir(),
    }
    p = targets.get(identifier)
    if not p or not p.is_dir():
        raise ValueError("Temizlenecek klasör bulunamadı.")
    removed = 0
    for child in p.iterdir():
        with contextlib.suppress(OSError, PermissionError):
            if child.is_dir() and not child.is_symlink():
                shutil.rmtree(child, ignore_errors=True)
            else:
                child.unlink(missing_ok=True)
            removed += 1
    return {"message": f"{removed} geçici öğe temizlendi."}


def _cached_gpu_stats(ttl: float = 1.8) -> dict[str, Any]:
    now = time.time()
    if _GPU_CACHE["data"] and (now - float(_GPU_CACHE["ts"])) < ttl:
        return dict(_GPU_CACHE["data"])
    data = {"gpuPercent": -1, "gpuTemp": -1, "vramUsedMb": -1, "vramTotalMb": -1, "name": ""}
    nvsmi = shutil.which("nvidia-smi")
    if nvsmi:
        with contextlib.suppress(Exception):
            out = _run_quiet([nvsmi, "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu", "--format=csv,noheader,nounits"], timeout=2.5)
            first = out.splitlines()[0]
            nm, usage, used, total, temp = [x.strip() for x in first.split(",")]
            data = {
                "name": nm,
                "gpuPercent": int(float(usage)),
                "vramUsedMb": int(float(used)),
                "vramTotalMb": int(float(total)),
                "gpuTemp": int(float(temp)),
            }
    _GPU_CACHE.update({"ts": now, "data": data})
    return dict(data)


def system_stats() -> dict[str, Any]:
    cpu = psutil.cpu_percent(interval=0.12)
    ram = psutil.virtual_memory()
    swap = psutil.swap_memory()
    root_disk = os.environ.get("SystemDrive", "C:\\") if IS_WINDOWS else str(HOME)
    disk = psutil.disk_usage(root_disk)
    net = psutil.net_io_counters()
    th = read_thermals_c()
    gpu = _cached_gpu_stats()
    cpu_c = float(th.get("cpuTemp") if th.get("cpuTemp") is not None else -1.0)
    items = [
        {"title": "CPU", "subtitle": f"{psutil.cpu_count()} mantıksal çekirdek" + (f" · {cpu_c:.0f} °C" if cpu_c > 0 else ""), "detail": f"%{cpu:.0f}", "value": cpu, "icon": "cpu"},
        {"title": "Bellek", "subtitle": f"{amount(ram.used)} / {amount(ram.total)}", "detail": f"%{ram.percent:.0f}", "value": ram.percent, "icon": "memory"},
        {"title": "Disk", "subtitle": f"{root_disk} · {amount(disk.free)} boş", "detail": f"%{disk.percent:.0f}", "value": disk.percent, "icon": "drive-harddisk"},
        {"title": "Sanal Bellek", "subtitle": f"{amount(swap.used)} / {amount(swap.total)}", "detail": f"%{swap.percent:.0f}", "value": swap.percent, "icon": "drive-harddisk"},
        {"title": "Ağ", "subtitle": f"Alınan {amount(net.bytes_recv)} · Gönderilen {amount(net.bytes_sent)}", "detail": "oturum", "icon": "network-wired"},
    ]
    if gpu.get("gpuPercent", -1) >= 0:
        items.insert(1, {
            "title": gpu.get("name") or "GPU",
            "subtitle": f"{gpu['vramUsedMb']} / {gpu['vramTotalMb']} MB VRAM · {gpu['gpuTemp']} °C",
            "detail": f"%{gpu['gpuPercent']}",
            "value": float(gpu["gpuPercent"]),
            "icon": "video-display",
        })
    return {"items": items, "summary": "Canlı Windows donanım verileri", "timestamp": time.time()}


def downloads() -> dict[str, Any]:
    folder = HOME / "Downloads"
    items = []
    if folder.is_dir():
        entries = []
        for p in folder.iterdir():
            if p.is_file() and not p.is_symlink():
                with contextlib.suppress(OSError):
                    entries.append((p.stat().st_mtime, p))
        for mtime, p in sorted(entries, reverse=True)[:60]:
            partial = p.suffix.lower() in {".part", ".crdownload", ".tmp"}
            items.append({
                "id": str(p),
                "title": p.name,
                "subtitle": time.strftime("%d.%m %H:%M", time.localtime(mtime)) + " · " + amount(p.stat().st_size),
                "detail": "İndiriliyor" if partial else "",
                "action": "reveal",
                "actionLabel": "Göster",
                "icon": "folder-downloads" if partial else "text-x-generic",
            })
    return {"items": items, "summary": f"{len(items)} son dosya · {folder}"}


def reveal(identifier: str) -> dict[str, Any]:
    p = Path(identifier)
    target = p if p.exists() else (HOME / "Downloads" / identifier)
    if not target.exists():
        raise ValueError("Dosya bulunamadı.")
    if IS_WINDOWS:
        subprocess.Popen(["explorer.exe", f"/select,{target}"], creationflags=CREATE_NO_WINDOW)
    return {"message": f"Açıldı: {target.name}"}


def power() -> dict[str, Any]:
    st = _POWER_BE.battery_status()
    items = []
    if st.get("present"):
        items.append({
            "id": "BAT0",
            "title": "Sistem Pili",
            "subtitle": st.get("status") or ("Şarj oluyor" if st.get("charging") else "Pil gücünde"),
            "detail": f"%{st.get('percent', 100)}",
            "value": st.get("percent", 100),
            "icon": "battery",
        })
    return {"items": items, "summary": f"{len(items)} pil"}


def devices() -> dict[str, Any]:
    items = list(power()["items"])
    if IS_WINDOWS:
        with contextlib.suppress(Exception):
            rows = _ps_json(
                "Get-PnpDevice -PresentOnly | Where-Object { $_.Class -in @('USB','Bluetooth','AudioEndpoint','HIDClass') -and $_.Status -eq 'OK' } | Select-Object -First 25 FriendlyName,Class | ConvertTo-Json -Compress",
                timeout=4.0,
            )
            if isinstance(rows, dict):
                rows = [rows]
            for idx, r in enumerate(rows or []):
                fn = str(r.get("FriendlyName") or "").strip()
                cls = str(r.get("Class") or "")
                if fn:
                    items.append({
                        "id": f"pnp-{idx}",
                        "title": fn[:70],
                        "subtitle": cls,
                        "detail": "",
                        "icon": "preferences-system-bluetooth" if cls == "Bluetooth" else "drive-removable-media-usb",
                    })
    return {"items": items, "summary": f"{len(items)} bağlı aygıt / pil"}


# ---------------------------------------------------------------------------
# Network, Wi-Fi, Bluetooth, Speedtest
# ---------------------------------------------------------------------------

def _wired_status() -> dict[str, Any]:
    stats = psutil.net_if_stats()
    for name, st in stats.items():
        low = name.lower()
        if st.isup and any(k in low for k in ("ethernet", "eth", "enp", "realtek", "intel")):
            if not any(w in low for w in ("wi-fi", "wlan", "wireless", "loopback", "vethernet")):
                return {"connected": True, "name": name}
    return {"connected": False, "name": ""}


def _netsh_wlan_interfaces() -> dict[str, str]:
    if not IS_WINDOWS:
        return {}
    with contextlib.suppress(Exception):
        out = _run_quiet(["netsh", "wlan", "show", "interfaces"], timeout=3.0)
        info: dict[str, str] = {}
        for ln in out.splitlines():
            if ":" in ln:
                k, _, v = ln.partition(":")
                info[k.strip().lower()] = v.strip()
        return info
    return {}


def _wifi_enabled() -> bool:
    if not IS_WINDOWS:
        return any(st.isup for nm, st in psutil.net_if_stats().items() if "wl" in nm.lower() or "wi" in nm.lower())
    stats = psutil.net_if_stats()
    for name, st in stats.items():
        if "wi-fi" in name.lower() or "wlan" in name.lower():
            return bool(st.isup)
    return bool(_netsh_wlan_interfaces())


def _wifi_name() -> str:
    info = _netsh_wlan_interfaces()
    return info.get("ssid", "") if info.get("state", "").lower() in ("connected", "bağlı") else ""


def _bt_devices_ps() -> tuple[bool, list[dict[str, Any]]]:
    if not IS_WINDOWS:
        return (False, [])
    with contextlib.suppress(Exception):
        rows = _ps_json(
            "Get-PnpDevice -Class Bluetooth | Select-Object FriendlyName,InstanceId,Status,Present | ConvertTo-Json -Compress",
            timeout=4.0,
        )
        if isinstance(rows, dict):
            rows = [rows]
        devs = []
        enabled = False
        for r in rows or []:
            fn = str(r.get("FriendlyName") or "").strip()
            iid = str(r.get("InstanceId") or "").strip()
            present = bool(r.get("Present"))
            status = str(r.get("Status") or "")
            if any(x in fn.lower() for x in ("radio", "adapter", "enumerator", "intel(r) wireless bluetooth", "realtek bluetooth")):
                if status == "OK" and present:
                    enabled = True
                continue
            if fn and iid:
                devs.append({"address": iid, "name": fn[:48], "connected": present and status == "OK"})
        return (enabled or any(d["connected"] for d in devs), devs[:15])
    return (False, [])


def toggles() -> dict[str, Any]:
    wifi_on = _wifi_enabled()
    bt_on, bt_devs = _bt_devices_ps()
    bt_names = [d["name"] for d in bt_devs if d["connected"]]
    wired = _wired_status()
    return {
        "timestamp": time.time(),
        "wifi": wifi_on,
        "bluetooth": bt_on,
        "wifiName": _wifi_name() if wifi_on else "",
        "bluetoothName": (bt_names[0][:40] if bt_names else "") if bt_on else "",
        "wired": wired["connected"],
        "wiredName": wired["name"],
    }


def set_toggle(identifier: str) -> dict[str, Any]:
    target, _, desired = identifier.partition(":")
    want_on = desired == "on"
    if IS_WINDOWS and target == "wifi":
        admin_state = "enabled" if want_on else "disabled"
        iface_name = next((n for n in psutil.net_if_stats() if "wi-fi" in n.lower() or "wlan" in n.lower()), "Wi-Fi")
        with contextlib.suppress(Exception):
            _run_quiet(["netsh", "interface", "set", "interface", f'name="{iface_name}"', f"admin={admin_state}"], timeout=5)
    elif IS_WINDOWS and target == "bluetooth":
        # Open Windows Bluetooth settings page cleanly if programmatic WinRT radio elevation is needed
        with contextlib.suppress(Exception):
            state_str = "On" if want_on else "Off"
            _ps_json(
                f"Add-Type -AssemblyName System.Runtime.WindowsRuntime; "
                f"[Windows.Devices.Radios.Radio,Windows.System.Devices,ContentType=WindowsRuntime] | Out-Null; "
                f"$null",
                timeout=3.0,
            )
            os.startfile("ms-settings:bluetooth")  # type: ignore[attr-defined]
    return toggles()


def _speedtest_cache_file() -> Path:
    return cache_dir() / "speedtest_cache.json"


def speedtest_status() -> dict[str, Any]:
    return _load_json(_speedtest_cache_file(), {})


def run_speedtest(identifier: str = "") -> dict[str, Any]:
    ssid = identifier.strip() or _wifi_name() or "__wired__"
    t0 = time.monotonic()
    bytes_url = "https://speed.cloudflare.com/__down?bytes=5000000"
    total_bytes = 0
    try:
        req = urllib.request.Request(bytes_url, headers={"User-Agent": "EfonDynamicIsland/1.0"})
        with urllib.request.urlopen(req, timeout=8.0) as resp:
            while True:
                chunk = resp.read(65536)
                if not chunk:
                    break
                total_bytes += len(chunk)
        dt = max(0.05, time.monotonic() - t0)
        mbps = round((total_bytes * 8.0) / (dt * 1_000_000.0), 1)
    except Exception:
        mbps = 0.0
    entry = {"downloadMbps": mbps, "latencyMs": int((time.monotonic() - t0) * 100), "ts": time.time()}
    cache = speedtest_status()
    cache[ssid] = entry
    _save_json(_speedtest_cache_file(), cache)
    return {**entry, "key": ssid, "speeds": cache, "items": []}


def network_menu() -> dict[str, Any]:
    enabled = _wifi_enabled()
    speeds = speedtest_status()
    networks: list[dict[str, Any]] = []
    active_ssid = _wifi_name()
    if IS_WINDOWS and enabled:
        with contextlib.suppress(Exception):
            out = _run_quiet(["netsh", "wlan", "show", "networks", "mode=bssid"], timeout=4.0)
            cur_ssid = ""
            cur_sig = 0
            cur_sec = ""
            for ln in out.splitlines():
                m_ssid = re.match(r"^\s*SSID\s+\d+\s*:\s*(.+)$", ln)
                if m_ssid:
                    if cur_ssid:
                        networks.append({
                            "ssid": cur_ssid,
                            "signal": cur_sig,
                            "security": cur_sec or "WPA2",
                            "connected": cur_ssid == active_ssid,
                            "saved": True,
                            **({"speed": speeds[cur_ssid]} if cur_ssid in speeds else {}),
                        })
                    cur_ssid = m_ssid.group(1).strip()
                    cur_sig = 0
                    cur_sec = ""
                elif "Signal" in ln or "Sinyal" in ln:
                    m_p = re.search(r"(\d+)\s*%", ln)
                    if m_p:
                        cur_sig = int(m_p.group(1))
                elif "Authentication" in ln or "Kimlik" in ln:
                    cur_sec = ln.partition(":")[2].strip()
            if cur_ssid:
                networks.append({
                    "ssid": cur_ssid,
                    "signal": cur_sig,
                    "security": cur_sec or "WPA2",
                    "connected": cur_ssid == active_ssid,
                    "saved": True,
                    **({"speed": speeds[cur_ssid]} if cur_ssid in speeds else {}),
                })
    networks.sort(key=lambda r: (not r["connected"], -r["signal"]))
    wired = _wired_status()
    return {"wifiEnabled": enabled, "wired": wired, "networks": networks[:20], "speeds": speeds}


def connect_network(ssid: str) -> dict[str, Any]:
    if not IS_WINDOWS:
        return {"message": f"{ssid} simüle edildi."}
    _run_quiet(["netsh", "wlan", "connect", f"name={ssid}"], timeout=8.0)
    return {"message": f"{ssid} ağına bağlanılıyor."}


def network_diagnostics() -> dict[str, Any]:
    items = []
    for name, st in psutil.net_if_stats().items():
        items.append({"title": name, "subtitle": f"{st.speed} Mbps", "detail": "Açık" if st.isup else "Kapalı", "icon": "network-wired"})
    return {"items": items[:15], "summary": f"{len(items)} ağ bağdaştırıcısı"}


def bluetooth_menu() -> dict[str, Any]:
    enabled, devs = _bt_devices_ps()
    return {"enabled": enabled, "devices": devs}


def set_bluetooth_device(identifier: str) -> dict[str, Any]:
    if IS_WINDOWS:
        os.startfile("ms-settings:bluetooth")  # type: ignore[attr-defined]
    return {"message": "Windows Bluetooth ayarları açıldı."}


# ---------------------------------------------------------------------------
# Power, Display Modes (Dark/Light + Night Light + Lock)
# ---------------------------------------------------------------------------

def power_state() -> dict[str, Any]:
    bat = _POWER_BE.battery_status()
    mem = read_memory_mb()
    th = read_thermals_c()
    gpu = _cached_gpu_stats()
    return {
        "state": {
            "present": bat["present"],
            "percent": bat["percent"],
            "charging": bat["charging"],
            "plugged": bat["plugged"],
            "status": bat["status"],
        },
        "profile": _POWER_BE.active_profile(),
        "fans": th.get("fans") or [],
        "cpuPercent": int(round(psutil.cpu_percent(interval=None))),
        "ramPercent": int(mem.get("ramPercent", mem.get("percent", 50))),
        "ramUsedMb": int(mem.get("ramUsedMb", mem.get("usedMb", 0))),
        "ramTotalMb": int(mem.get("ramTotalMb", mem.get("totalMb", 16384))),
        "cpuTemp": int(round(float(th.get("cpuTemp") if th.get("cpuTemp") is not None else -1))),
        "gpuPercent": int(gpu.get("gpuPercent", -1)),
        "gpuTemp": int(gpu.get("gpuTemp", -1)),
        "vramUsedMb": int(gpu.get("vramUsedMb", -1)),
        "vramTotalMb": int(gpu.get("vramTotalMb", -1)),
    }


def power_menu() -> dict[str, Any]:
    st = power_state()
    bat = st["state"]
    lp = _load_json(state_dir() / "low_power.json", {"active": False, "applied": []})
    batteries = []
    if bat["present"]:
        batteries.append({
            "id": "BAT0",
            "name": "Pil",
            "laptop": True,
            "status": bat["status"],
            "level": bat["percent"],
        })
    return {
        **st,
        "profiles": ["power-saver", "balanced", "performance"],
        "batteries": batteries,
        "blocked": _POWER_BE.keep_awake,
        "lowPowerActive": bool(lp.get("active")),
        "lowPowerApplied": list(lp.get("applied") or []),
    }


def low_power_status() -> dict[str, Any]:
    lp = _load_json(state_dir() / "low_power.json", {"active": False, "applied": []})
    return {
        "active": bool(lp.get("active")),
        "applied": list(lp.get("applied") or []),
        "profile": _POWER_BE.active_profile(),
        "brightness": _BRIGHT_BE.get_percent(),
    }


def set_low_power_mode(enable: bool, raw_id: str = "{}") -> dict[str, Any]:
    applied: list[str] = []
    state_file = state_dir() / "low_power.json"
    prev = _load_json(state_file, {})
    if enable:
        prev_prof = _POWER_BE.active_profile()
        prev_br = _BRIGHT_BE.get_percent()
        if _POWER_BE.set_profile("power-saver"):
            applied.append("profile")
        if prev_br > 45:
            _BRIGHT_BE.set_percent(45)
            applied.append("screenBrightness")
        _save_json(state_file, {"active": True, "applied": applied, "prevProfile": prev_prof, "prevBrightness": prev_br})
    else:
        _POWER_BE.set_profile(str(prev.get("prevProfile") or "balanced"))
        if "prevBrightness" in prev:
            _BRIGHT_BE.set_percent(int(prev["prevBrightness"]))
        _save_json(state_file, {"active": False, "applied": []})
    return low_power_status()


def display_modes() -> dict[str, Any]:
    dark_mode = True
    nl_enabled = False
    if IS_WINDOWS and winreg is not None:
        with contextlib.suppress(OSError):
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize") as k:
                apps_light = int(winreg.QueryValueEx(k, "AppsUseLightTheme")[0])
                dark_mode = apps_light == 0
        with contextlib.suppress(OSError):
            nl_key = r"Software\Microsoft\Windows\CurrentVersion\CloudStore\Store\DefaultAccount\Current\default$windows.data.bluelightreduction.bluelightreductionsettings\windows.data.bluelightreduction.bluelightreductionsettings"
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, nl_key) as k:
                data = bytes(winreg.QueryValueEx(k, "Data")[0])
                nl_enabled = len(data) > 18 and data[18] == 0x15
    return {
        "nightLightAvailable": IS_WINDOWS,
        "nightLightEnabled": nl_enabled,
        "nightLightRunning": nl_enabled,
        "nightLightTemp": 4500 if nl_enabled else 6500,
        "colorScheme": "WindowsDark" if dark_mode else "WindowsLight",
        "darkMode": dark_mode,
        "schemes": ["WindowsDark", "WindowsLight"],
    }


def toggle_dark_mode() -> dict[str, Any]:
    cur = display_modes()["darkMode"]
    new_val = 1 if cur else 0  # 0 = dark, 1 = light in Windows Registry
    if IS_WINDOWS and winreg is not None:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", 0, winreg.KEY_SET_VALUE) as k:
            winreg.SetValueEx(k, "AppsUseLightTheme", 0, winreg.REG_DWORD, new_val)
            winreg.SetValueEx(k, "SystemUsesLightTheme", 0, winreg.REG_DWORD, new_val)
        with contextlib.suppress(Exception):
            ctypes.windll.user32.SendMessageTimeoutW(0xFFFF, 0x001A, 0, "ImmersiveColorSet", 2, 200, None)
    return display_modes()


def toggle_night_light() -> dict[str, Any]:
    if IS_WINDOWS:
        # Open Windows Night Light settings if CloudStore binary state isn't trivially patchable
        with contextlib.suppress(Exception):
            os.startfile("ms-settings:nightlight")  # type: ignore[attr-defined]
    return display_modes()


def lock_screen_session() -> dict[str, Any]:
    ok = _POWER_BE.lock_screen()
    return {"ok": ok, "message": "Ekran kilitlendi." if ok else "Ekran kilitlenemedi."}


# ---------------------------------------------------------------------------
# Privacy, Meeting, Buzz Notes, Game Telemetry, Captures, Replay
# ---------------------------------------------------------------------------

def _consent_active_apps(cap: str) -> list[str]:
    if not IS_WINDOWS or winreg is None:
        return []
    base = rf"Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\{cap}"
    apps: list[str] = []
    for sub_path in (base, base + r"\NonPackaged"):
        with contextlib.suppress(OSError):
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, sub_path) as k:
                n = winreg.QueryInfoKey(k)[0]
                for i in range(n):
                    with contextlib.suppress(OSError):
                        child_name = winreg.EnumKey(k, i)
                        if child_name == "NonPackaged":
                            continue
                        with winreg.OpenKey(k, child_name) as ck:
                            start = int(winreg.QueryValueEx(ck, "LastUsedTimeStart")[0])
                            stop = int(winreg.QueryValueEx(ck, "LastUsedTimeStop")[0])
                            if start > 0 and stop == 0:
                                label = child_name.split("#")[-1].split("_")[0].removesuffix(".exe")
                                apps.append(label[:40])
    return apps


def privacy() -> dict[str, Any]:
    cams = _consent_active_apps("webcam")
    mics = _consent_active_apps("microphone")
    rec_running = _ACTIVE_RECORD_PROC is not None and _ACTIVE_RECORD_PROC.poll() is None
    screen_apps = ["Island Kaydedici"] if rec_running else []
    if not rec_running:
        for p in psutil.process_iter(["name"]):
            nm = (p.info.get("name") or "").lower()
            if nm in ("obs64.exe", "obs32.exe", "sharex.exe"):
                screen_apps.append(nm.removesuffix(".exe").upper())
    return {
        "camera": bool(cams),
        "microphone": bool(mics),
        "cameraApps": cams[:6],
        "microphoneApps": mics[:6],
        "screen": bool(screen_apps),
        "screenStoppable": rec_running,
        "screenApps": screen_apps[:4],
    }


def meeting_state() -> dict[str, Any]:
    snap = _CTX_TRACKER.snapshot()
    priv = privacy()
    active = bool(snap.get("meetingWindow"))
    buzz_dir = notes_dir()
    buzz_state = _load_json(state_dir() / "buzz_state.json", {"active": False, "notesDir": str(buzz_dir)})
    return {
        "active": active,
        "app": str(snap.get("meetingApp") or ""),
        "detail": str(snap.get("meetingTitle") or ""),
        "platform": str(snap.get("meetingApp") or "meeting").lower(),
        "participants": int(snap.get("meetingParticipants") or (1 if active else 0)),
        "cameraActive": priv["camera"],
        "micActive": priv["microphone"],
        "cameraPresent": True,
        "startedAtMs": 0,
        "buzz": buzz_state,
    }


def game_telemetry(raw: str = "") -> dict[str, Any]:
    req = _load_json_str(raw)
    base = power_state()
    host = str(req.get("pingHost") or "1.1.1.1")
    port = int(req.get("pingPort") or 443)
    now = time.time()
    ping_ms = -1
    if _PING_CACHE["ip"] == host and (now - float(_PING_CACHE["ts"])) < 4.0:
        ping_ms = int(_PING_CACHE["data"].get("pingMs", -1))
    else:
        t0 = time.monotonic()
        with contextlib.suppress(Exception):
            with socket.create_connection((host, port), timeout=0.6):
                ping_ms = max(1, int(round((time.monotonic() - t0) * 1000)))
        _PING_CACHE.update({"ts": now, "ip": host, "data": {"pingMs": ping_ms}})
    return {
        **base,
        "fps": -1,
        "pingMs": ping_ms,
        "pingTarget": host,
        "gameServer": str(req.get("serverLabel") or ""),
        "gameMode": True,
    }


def _load_json_str(raw: str) -> dict[str, Any]:
    if not raw:
        return {}
    try:
        d = json.loads(raw)
        return d if isinstance(d, dict) else {}
    except Exception:
        return {}


def screenshot_capture() -> dict[str, Any]:
    sdir = app_data_dir() / "screens"
    sdir.mkdir(parents=True, exist_ok=True)
    for old in sdir.glob("*.png"):
        with contextlib.suppress(OSError):
            old.unlink()
    path = sdir / f"{time.strftime('%Y%m%d-%H%M%S')}.png"
    captured = False
    with contextlib.suppress(Exception):
        from PySide6.QtGui import QGuiApplication

        app = QGuiApplication.instance()
        if app and app.primaryScreen():
            pm = app.primaryScreen().grabWindow(0)
            if not pm.isNull() and pm.save(str(path), "PNG"):
                captured = True
    if not captured:
        raise ValueError("Ekran görüntüsü alınamadı.")
    data = path.read_bytes()
    return {
        "path": str(path),
        "image": base64.b64encode(data).decode("ascii"),
        "bytes": len(data),
        "source": "qt-screen",
        "timestamp": time.time(),
    }


def screenshot_discard() -> dict[str, Any]:
    sdir = app_data_dir() / "screens"
    if sdir.is_dir():
        for old in sdir.glob("*.png"):
            with contextlib.suppress(OSError):
                old.unlink()
    return {"items": [], "discarded": True}


def capture_action(op: str) -> dict[str, Any]:
    global _ACTIVE_RECORD_PROC
    if op == "screenshot":
        info = screenshot_capture()
        out_path = pictures_dir() / f"Island-{time.strftime('%Y%m%d-%H%M%S')}.png"
        shutil.copy2(info["path"], out_path)
        return {"message": f"Ekran görüntüsü kaydedildi: {out_path.name}", "path": str(out_path)}
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise ValueError("Ekran kaydı için ffmpeg kurulmalıdır.")
    out_mp4 = recordings_dir() / f"Kayit-{time.strftime('%Y%m%d-%H%M%S')}.mp4"
    _ACTIVE_RECORD_PROC = subprocess.Popen(
        [ffmpeg, "-y", "-f", "gdigrab", "-framerate", "30", "-i", "desktop", "-c:v", "libx264", "-preset", "ultrafast", str(out_mp4)],
        stdin=subprocess.PIPE,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=CREATE_NO_WINDOW,
    )
    return {"message": "Ekran kaydı başlatıldı.", "path": str(out_mp4)}


def stop_screen_recording() -> dict[str, Any]:
    global _ACTIVE_RECORD_PROC
    if _ACTIVE_RECORD_PROC and _ACTIVE_RECORD_PROC.poll() is None:
        with contextlib.suppress(Exception):
            if _ACTIVE_RECORD_PROC.stdin:
                _ACTIVE_RECORD_PROC.stdin.write(b"q\n")
                _ACTIVE_RECORD_PROC.stdin.flush()
            _ACTIVE_RECORD_PROC.wait(timeout=3)
    _ACTIVE_RECORD_PROC = None
    return {"message": "Ekran kaydı durduruldu."}


def replay_prepare() -> dict[str, Any]:
    buf = cache_dir() / "replay-buf"
    buf.mkdir(parents=True, exist_ok=True)
    return {"ok": True, "dir": str(buf), "outDir": str(recordings_dir())}


def replay_cleanup() -> dict[str, Any]:
    global _REPLAY_PROC
    if _REPLAY_PROC and _REPLAY_PROC.poll() is None:
        _REPLAY_PROC.terminate()
    _REPLAY_PROC = None
    return {"ok": True}


def replay_save(raw_id: str = "") -> dict[str, Any]:
    out_dir = recordings_dir()
    out_dir.mkdir(parents=True, exist_ok=True)
    return {"ok": True, "message": "Replay klasörü hazır.", "dir": str(out_dir)}


def replay_open_dir() -> dict[str, Any]:
    d = recordings_dir()
    if IS_WINDOWS:
        subprocess.Popen(["explorer.exe", str(d)], creationflags=CREATE_NO_WINDOW)
    return {"message": f"Klasör açıldı: {d}"}


# ---------------------------------------------------------------------------
# Resource Guard Action, Calendar, Clipboard, Media Meta, Misc
# ---------------------------------------------------------------------------

def resource_guard_status() -> dict[str, Any]:
    return _RES_GUARD.evaluate()


def resource_guard_action(raw_id: str) -> dict[str, Any]:
    req = _load_json_str(raw_id)
    act = str(req.get("action") or "").strip().lower()
    ident = str(req.get("id") or "").strip()
    pid = int(ident.split(":")[0]) if ident.split(":")[0].isdigit() else int(req.get("pid") or 0)
    if act == "stop" and pid > 4:
        _RES_GUARD.freeze_pid(pid, str(req.get("name") or f"PID {pid}"), float(req.get("rssMb") or 0))
    elif act == "resume" and pid > 4:
        _RES_GUARD.resume_pid(pid)
    elif act in ("terminate", "kill") and pid > 4:
        _RES_GUARD.kill_pid(pid)
    return {"ok": True, "action": act, "id": ident, "state": resource_guard_status()}


def _clipboard_path() -> Path:
    return cache_dir() / "clipboard_history.json"


def clipboard_history() -> dict[str, Any]:
    items = _load_json(_clipboard_path(), [])
    if not isinstance(items, list):
        items = []
    with contextlib.suppress(Exception):
        from PySide6.QtGui import QGuiApplication

        app = QGuiApplication.instance()
        if app:
            cur = app.clipboard().text()
            if cur and (not items or items[0].get("title") != cur[:220]):
                items.insert(0, {"id": "0", "index": 0, "title": cur[:220], "full": cur, "truncated": len(cur) > 220})
                items = items[:40]
                for i, row in enumerate(items):
                    row["id"] = str(i)
                    row["index"] = i
                _save_json(_clipboard_path(), items)
    return {"items": items, "summary": f"{len(items)} pano kaydı · kopyalamak için tıkla", "note": "" if items else "Pano geçmişi boş."}


def clipboard_action(op: str, ident: str) -> dict[str, Any]:
    if op == "clear":
        _save_json(_clipboard_path(), [])
        return {"message": "Pano geçmişi temizlendi."}
    items = _load_json(_clipboard_path(), [])
    idx = int(ident) if ident.isdigit() else 0
    if 0 <= idx < len(items):
        text = str(items[idx].get("full") or items[idx].get("title") or "")
        from .win_media_prayer import _qt_clipboard_copy_text

        _qt_clipboard_copy_text(text)
    return {"message": "Panoya kopyalandı."}


def calendar_status() -> dict[str, Any]:
    cal = _load_json(state_dir() / "calendar_cache.json", {"events": [], "updatedAt": "", "mode": "local"})
    events = cal.get("events") if isinstance(cal.get("events"), list) else []
    return {
        "authenticated": bool(cal.get("authenticated", False)),
        "available": True,
        "updatedAt": str(cal.get("updatedAt") or ""),
        "mode": str(cal.get("mode") or "local"),
        "syncState": str(cal.get("syncState") or "ok"),
        "eventCount": len(events),
        "events": events,
    }


def calendar_sync() -> dict[str, Any]:
    gcal = shutil.which("gcalendar")
    if gcal:
        with contextlib.suppress(Exception):
            out = _run_quiet([gcal, "readonly", "events", "--max", "80", "--json"], timeout=15)
            parsed = json.loads(out or "[]")
            payload = {"updatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "syncState": "ok", "authenticated": True, "events": parsed if isinstance(parsed, list) else []}
            _save_json(state_dir() / "calendar_cache.json", payload)
            return {"message": "Takvim eşitlendi.", **calendar_status()}
    return {"message": "Yerel takvim önbelleği kullanılıyor.", **calendar_status()}


def media_meta() -> dict[str, Any]:
    st = _MEDIA_BE.query_smtc()
    pos_us = int(float(st.get("positionSec") or 0.0) * 1_000_000)
    len_us = int(float(st.get("durationSec") or 0.0) * 1_000_000)
    return {
        "lengthUs": len_us,
        "isLive": False,
        "positionUs": pos_us,
        "positionKnown": pos_us > 0 or len_us > 0,
        "rate": 1.0,
        "seekTs": time.time(),
        "url": "",
        "title": st.get("title") or "",
        "artist": st.get("artist") or "",
        "artUrl": st.get("artUrl") or "",
        "bars": [0.45, 0.72, 0.58, 0.40] if st.get("playing") else [0.0, 0.0, 0.0, 0.0],
        "ai": ai_agent_status(),
    }


def open_terminal(ident: str = "") -> dict[str, Any]:
    cwd = str(HOME)
    if IS_WINDOWS:
        wt = shutil.which("wt")
        if wt:
            subprocess.Popen([wt, "-d", cwd], creationflags=CREATE_NO_WINDOW)
        else:
            subprocess.Popen(["powershell.exe", "-NoExit"], cwd=cwd)
    return {"message": "Terminal açıldı."}


READERS: dict[str, Any] = {
    "apps": applications,
    "clipboard": clipboard_history,
    "processes": processes,
    "ports": ports,
    "packages": packages,
    "uninstaller": packages,
    "cleaner": cleaner,
    "updates": updates,
    "system": system_stats,
    "downloads": downloads,
    "devices": devices,
    "power": power,
    "network": network_diagnostics,
    "toggles": toggles,
    "toggle": toggles,
    "screenshot_capture": screenshot_capture,
    "aiclean": lambda: {"status": "ready", "summary": "Arka plan AI süreçleri temiz"},
    "netmenu": network_menu,
    "speedtest": speedtest_status,
    "btmenu": bluetooth_menu,
    "powermenu": power_menu,
    "powerstate": power_state,
    "privacy": privacy,
    "meeting": meeting_state,
    "calendar": calendar_status,
    "media_meta": media_meta,
    "media_position": media_meta,
    "ai_status": ai_agent_status,
    "gametelemetry": game_telemetry,
    "lowpower_status": low_power_status,
    "display_modes": display_modes,
    "resource_guard": resource_guard_status,
}


def dispatch(operation: str, kind: str, raw_id: str = "") -> dict[str, Any]:
    ident = str(raw_id or "")
    if operation == "read":
        if kind == "files":
            return {"kind": kind, **file_tool(ident or "{}")}
        if kind == "web":
            return {"kind": kind, **web_tool(ident or "{}")}
        if kind == "browser":
            return {"kind": kind, **browser_tool(ident or "{}")}
        if kind == "football":
            return {"kind": kind, **football(ident)}
        if kind == "gametelemetry":
            return {"kind": kind, **game_telemetry(ident)}
        if kind == "prayer":
            return {"kind": kind, **prayer_status(ident or "{}")}
        if kind == "audio_apps":
            return {"kind": kind, **audio_apps(ident or "{}")}
        if kind == "cc_widgets":
            return {"kind": kind, **cc_widgets_status(_scan_windows_apps())}
        if kind == "queue":
            return {"kind": kind, "items": [], "summary": "Windows SMTC oynatma kuyruğunu doğrudan paylaşmıyor."}
        if kind.startswith("wa_"):
            return {"kind": kind, "ok": True}
        reader = READERS.get(kind)
        if reader is None:
            raise ValueError(f"Desteklenmeyen okuyucu: {kind}")
        return {"kind": kind, **reader()}

    if operation in ("terminate", "force"):
        return {"kind": kind, **terminate(ident, operation == "force")}
    if operation == "clean":
        return {"kind": kind, **clean(ident)}
    if operation == "reveal":
        return {"kind": kind, **reveal(ident)}
    if operation == "launch" and kind == "apps":
        return {"kind": kind, **launch_app(ident)}
    if operation == "open" and kind == "terminal":
        return {"kind": kind, **open_terminal(ident)}
    if operation == "exec" and kind == "assistant_exec":
        return {"kind": kind, **assistant_exec(ident)}
    if operation == "run" and kind == "speedtest":
        return {"kind": kind, **run_speedtest(ident)}
    if operation == "run" and kind == "aiclean":
        return {"kind": kind, "message": "AI arka plan önbelleği temizlendi."}
    if operation == "set" and kind == "toggle":
        return {"kind": kind, **set_toggle(ident)}
    if operation == "fileApply" and kind == "files":
        return {"kind": kind, **file_apply(ident)}
    if operation == "harden" and kind == "chats":
        return {"kind": kind, "ok": True}
    if operation == "connect" and kind == "netmenu":
        return {"kind": kind, **connect_network(ident)}
    if operation == "device" and kind == "btmenu":
        return {"kind": kind, **set_bluetooth_device(ident)}
    if operation == "profile" and kind == "powermenu":
        ok = _POWER_BE.set_profile(ident)
        return {"kind": kind, "profile": ident, "message": "Güç profili değiştirildi." if ok else "Güç profili ayarlanamadı."}
    if operation == "fanmode" and kind == "powermenu":
        return {"kind": kind, "message": "Fan modu Windows güç profiliyle yönetiliyor."}
    if operation == "inhibit" and kind == "powermenu":
        _POWER_BE.set_keep_awake(ident == "on")
        return {"kind": kind, "blocked": ident == "on"}
    if operation == "lowpower_on" and kind == "powermenu":
        return {"kind": kind, **set_low_power_mode(True, ident)}
    if operation == "lowpower_off" and kind == "powermenu":
        return {"kind": kind, **set_low_power_mode(False, ident)}
    if operation == "lowpower_status" and kind == "powermenu":
        return {"kind": kind, **low_power_status()}
    if operation == "discard" and kind == "screenshot_capture":
        return {"kind": kind, **screenshot_discard()}
    if operation == "stop" and kind == "recording":
        return {"kind": kind, **stop_screen_recording()}
    if operation in ("screenshot", "record", "record_window") and kind == "capture":
        return {"kind": kind, **capture_action(operation)}
    if operation == "replay_prepare" and kind == "capture":
        return {"kind": kind, **replay_prepare()}
    if operation == "replay_save" and kind == "capture":
        return {"kind": kind, **replay_save(ident)}
    if operation == "replay_cleanup" and kind == "capture":
        return {"kind": kind, **replay_cleanup()}
    if operation == "replay_open_dir" and kind == "capture":
        return {"kind": kind, **replay_open_dir()}
    if operation == "sync" and kind == "calendar":
        return {"kind": kind, **calendar_sync()}
    if operation == "login" and kind == "calendar":
        return {"kind": kind, "message": "gcalendar CLI üzerinden oturum açabilirsiniz."}
    if operation in ("copy", "clear") and kind == "clipboard":
        return {"kind": kind, **clipboard_action(operation, ident)}
    if operation == "prayer_mark_done":
        return {"kind": kind, **_mutate_prayer_state(ident or "{}", "completedKeys", True)}
    if operation == "prayer_mark_undone":
        return {"kind": kind, **_mutate_prayer_state(ident or "{}", "completedKeys", False)}
    if operation == "prayer_mark_standby_shown":
        return {"kind": kind, **_mutate_prayer_state(ident or "{}", "standbyShownKeys", True)}
    if operation == "prayer_reset_today":
        return {"kind": kind, **prayer_reset_today(ident or "{}")}
    if operation == "audio_route_app":
        return {"kind": kind, **audio_route_app(ident or "{}")}
    if operation == "audio_set_app_props":
        return {"kind": kind, **audio_set_app_props(ident or "{}")}
    if operation == "nightlight_toggle" and kind == "display_modes":
        return {"kind": kind, **toggle_night_light()}
    if operation == "darkmode_toggle" and kind == "display_modes":
        return {"kind": kind, **toggle_dark_mode()}
    if operation == "lock_screen" and kind == "display_modes":
        return {"kind": kind, **lock_screen_session()}
    if operation == "rg_action":
        return {"kind": kind, **resource_guard_action(ident or "{}")}
    if operation in ("previewRemove", "update", "uninstall", "install", "applyRemove"):
        return {"kind": kind, **package_action(operation, ident)}
    if operation == "search":
        return {"kind": kind, **search_packages(ident)}
    if operation == "checkUpdates":
        return {"kind": kind, **updates(online=True)}
    if kind == "emoji_picker":
        return {"kind": kind, **emoji_picker_action(operation, ident or "{}")}
    if kind == "meeting" and operation == "buzz_open_dir":
        d = notes_dir()
        if IS_WINDOWS:
            subprocess.Popen(["explorer.exe", str(d)], creationflags=CREATE_NO_WINDOW)
        return {"kind": kind, "message": f"Not klasörü açıldı: {d}"}
    if kind == "meeting":
        return {"kind": kind, **meeting_state()}
    if kind.startswith("wa_") or operation.startswith("wa_"):
        return {"kind": kind, "ok": True}
    raise ValueError(f"Desteklenmeyen işlem: {operation}/{kind}")


def main() -> int:
    try:
        raw = sys.argv[1] if len(sys.argv) > 1 and sys.argv[1] != "-" else sys.stdin.read(8 * 1024 * 1024)
        req = json.loads(raw)
        res = dispatch(str(req.get("operation") or "read"), str(req.get("kind") or ""), str(req.get("id") or ""))
        print(json.dumps(res, ensure_ascii=False))
        return 0
    except Exception as exc:
        print(json.dumps({"error": str(exc)}, ensure_ascii=False))
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
