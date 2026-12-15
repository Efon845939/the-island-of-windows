# SPDX-License-Identifier: GPL-3.0-or-later
"""Windows memory, CPU, GPU thermal monitor and non-cascading process freeze/resume/kill guard."""
from __future__ import annotations
import ctypes
from ctypes import wintypes
import json
import os
from pathlib import Path
import subprocess
import time

from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, resolve_bin, state_dir

PROTECTED_PROCESSES = frozenset({
    "system", "smss.exe", "csrss.exe", "wininit.exe", "services.exe", "lsass.exe",
    "svchost.exe", "dwm.exe", "explorer.exe", "winlogon.exe", "fontdrvhost.exe",
    "sihost.exe", "taskhostw.exe", "ctfmon.exe", "runtimebroker.exe",
    "python.exe", "pythonw.exe", "efondynamicisland.exe", "ollama.exe",
})


def read_memory_mb() -> dict[str, int]:
    try:
        import psutil
        vm = psutil.virtual_memory()
        total = max(1, int(round(vm.total / (1024 * 1024))))
        avail = max(0, int(round(vm.available / (1024 * 1024))))
        return {
            "totalMb": total, "ramTotalMb": total,
            "availMb": avail, "ramAvailMb": avail,
            "usedMb": max(0, total - avail), "ramUsedMb": max(0, total - avail),
            "percent": int(round(vm.percent)), "ramPercent": int(round(vm.percent)),
        }
    except Exception:
        return {
            "totalMb": 16384, "ramTotalMb": 16384,
            "availMb": 8192, "ramAvailMb": 8192,
            "usedMb": 8192, "ramUsedMb": 8192,
            "percent": 50, "ramPercent": 50,
        }


def read_thermals_c() -> dict[str, object]:
    gpu_c = None
    nv = resolve_bin("nvidia-smi")
    if nv and (os.path.isabs(nv) or IS_WINDOWS):
        try:
            res = subprocess.run(
                [nv, "--query-gpu=temperature.gpu", "--format=csv,noheader,nounits"],
                capture_output=True, text=True, timeout=1.5, creationflags=CREATE_NO_WINDOW
            )
            if res.returncode == 0:
                vals = [float(x.strip()) for x in res.stdout.splitlines() if x.strip().replace(".", "").isdigit()]
                if vals:
                    gpu_c = max(vals)
        except Exception:
            pass
    cpu_c = None
    if IS_WINDOWS:
        try:
            res = subprocess.run(
                [resolve_bin("powershell"), "-NoProfile", "-Command",
                 "(Get-CimInstance -Namespace root/WMI -ClassName MSAcpi_ThermalZoneTemperature | Select-Object -ExpandProperty CurrentTemperature | Measure-Object -Maximum).Maximum"],
                capture_output=True, text=True, timeout=1.5, creationflags=CREATE_NO_WINDOW
            )
            raw = (res.stdout or "").strip()
            if res.returncode == 0 and raw:
                val = (float(raw) / 10.0) - 273.15
                if 0 < val < 130:
                    cpu_c = round(val, 1)
        except Exception:
            pass
    else:
        try:
            import psutil
            temps = psutil.sensors_temperatures() or {}
            best = [e.current for entries in temps.values() for e in entries if getattr(e, "current", 0) > 0]
            if best:
                cpu_c = round(max(best), 1)
        except Exception:
            pass
    hot = max([v for v in (cpu_c, gpu_c) if v is not None], default=0.0)
    return {
        "cpuC": cpu_c, "gpuC": gpu_c, "maxC": hot,
        "cpuTemp": -1.0 if cpu_c is None else float(cpu_c),
        "gpuTemp": -1.0 if gpu_c is None else float(gpu_c),
        "maxTemp": float(hot),
        "fans": [],
    }


def top_processes(limit: int = 8) -> list[dict[str, object]]:
    rows: list[dict[str, object]] = []
    own_pid = os.getpid()
    try:
        import psutil
        for p in psutil.process_iter(["pid", "name", "memory_info", "status"]):
            try:
                info = p.info
                pid = int(info.get("pid") or 0)
                if pid <= 4 or pid == own_pid:
                    continue
                name = str(info.get("name") or "")
                low = name.lower()
                if low in PROTECTED_PROCESSES:
                    continue
                mi = info.get("memory_info")
                rss_mb = round((mi.rss / (1024 * 1024)), 1) if mi else 0.0
                if rss_mb < 20.0:
                    continue
                st = str(info.get("status") or "").lower()
                rows.append({
                    "pid": pid,
                    "name": Path(name).stem or name,
                    "comm": name,
                    "rssMb": rss_mb,
                    "frozen": st == "stopped",
                })
            except Exception:
                continue
    except Exception:
        pass
    rows.sort(key=lambda r: float(r["rssMb"]), reverse=True)
    return rows[:limit]


class WinResourceGuard:
    """Monitors RAM/temperature safely without cascade freezes and preserves unfreeze actions."""

    def __init__(self, state_path: Path | None = None) -> None:
        self.state_path = state_path or (state_dir() / "resource_guard.json")
        self.frozen: dict[int, dict[str, object]] = {}
        self.last_freeze_at = 0.0
        self.last_warn_at = 0.0
        self.last_therm_at = 0.0
        self._load()

    def _load(self) -> None:
        if not self.state_path.is_file():
            return
        try:
            d = json.loads(self.state_path.read_text(encoding="utf-8"))
            if isinstance(d.get("frozen"), list):
                for item in d["frozen"]:
                    pid = int(item.get("pid") or 0)
                    if pid > 4:
                        self.frozen[pid] = dict(item)
        except Exception:
            pass

    def _save(self) -> None:
        self.state_path.parent.mkdir(parents=True, exist_ok=True)
        self.state_path.write_text(json.dumps({"frozen": list(self.frozen.values())}, ensure_ascii=False), encoding="utf-8")

    def freeze_pid(self, pid: int, name: str = "", rss_mb: float = 0.0) -> bool:
        if pid <= 4 or pid == os.getpid():
            return False
        if not IS_WINDOWS:
            self.frozen[pid] = {"pid": pid, "name": name or f"PID {pid}", "rssMb": rss_mb, "frozenAt": time.time()}
            self._save()
            return True
        try:
            k32 = ctypes.windll.kernel32
            nt = ctypes.windll.ntdll
            h = k32.OpenProcess(0x0800 | 0x1000, False, pid)  # PROCESS_SUSPEND_RESUME
            if not h:
                return False
            try:
                status = nt.NtSuspendProcess(wintypes.HANDLE(h))
                if status == 0:
                    self.frozen[pid] = {"pid": pid, "name": name or f"PID {pid}", "rssMb": rss_mb, "frozenAt": time.time()}
                    self._save()
                    return True
            finally:
                k32.CloseHandle(h)
        except Exception:
            pass
        return False

    def resume_pid(self, pid: int) -> bool:
        if pid not in self.frozen and not IS_WINDOWS:
            return False
        ok = False
        if not IS_WINDOWS:
            ok = True
        else:
            try:
                k32 = ctypes.windll.kernel32
                nt = ctypes.windll.ntdll
                h = k32.OpenProcess(0x0800 | 0x1000, False, pid)
                if h:
                    try:
                        ok = nt.NtResumeProcess(wintypes.HANDLE(h)) == 0
                    finally:
                        k32.CloseHandle(h)
            except Exception:
                ok = False
        self.frozen.pop(pid, None)
        self._save()
        return ok

    def kill_pid(self, pid: int) -> bool:
        self.frozen.pop(pid, None)
        self._save()
        if not IS_WINDOWS:
            return pid > 4 and pid != os.getpid()
        try:
            import psutil
            psutil.Process(pid).terminate()
            return True
        except Exception:
            return False

    def evaluate(
        self,
        *,
        enabled: bool = True,
        auto_freeze: bool = True,
        warn_avail_mb: int = 2500,
        crit_avail_mb: int = 1024,
        max_temp_c: int = 98,
        mem: dict[str, int] | None = None,
        thermals: dict[str, object] | None = None,
        procs: list[dict[str, object]] | None = None,
    ) -> dict[str, object]:
        m = mem or read_memory_mb()
        t = thermals or read_thermals_c()
        p_list = procs if procs is not None else top_processes(8)
        avail = int(m.get("availMb", m.get("ramAvailMb", 8192)))
        total_mb = int(m.get("totalMb", m.get("ramTotalMb", 16384)))
        now = time.monotonic()
        alert_obj = None
        if enabled:
            if avail <= max(256, crit_avail_mb):
                if auto_freeze and p_list and (now - self.last_freeze_at >= 45.0):
                    cand = next((r for r in p_list if not r.get("frozen") and int(r.get("pid") or 0) not in self.frozen), None)
                    if cand:
                        if self.freeze_pid(int(cand["pid"]), str(cand["name"]), float(cand.get("rssMb") or 0.0)):
                            self.last_freeze_at = now
                            alert_obj = {
                                "kind": "ram_critical_frozen",
                                "title": f"RAM Kritik ({avail} MB boş) — {cand['name']} donduruldu",
                                "message": f"{cand['name']} ({cand['rssMb']} MB) geçici olarak duraklatıldı.",
                                "pid": int(cand["pid"]),
                                "canUnfreeze": True,
                            }
                elif now - self.last_warn_at >= 30.0:
                    self.last_warn_at = now
                    alert_obj = {
                        "kind": "ram_critical",
                        "title": f"RAM Kritik ({avail} MB boş)",
                        "message": "Bellek daraldı; listeden bir uygulamayı durdurabilir veya dondurabilirsin.",
                    }
            elif avail <= max(512, warn_avail_mb) and (now - self.last_warn_at >= 60.0):
                self.last_warn_at = now
                alert_obj = {
                    "kind": "ram_warn",
                    "title": f"RAM Azalıyor ({avail} MB boş)",
                    "message": "Yüksek bellek kullanan uygulamaları Kontrol Merkezi'nden görebilirsin.",
                }
            hot = float(t.get("maxC", t.get("maxTemp", 0.0)) or 0.0)
            if hot >= float(max_temp_c) and (now - self.last_therm_at >= 30.0):
                self.last_therm_at = now
                alert_obj = alert_obj or {
                    "kind": "thermal_high",
                    "title": f"Yüksek Sıcaklık ({hot:.0f}°C)",
                    "message": "İşlemci veya ekran kartı sıcaklık eşiğine ulaştı.",
                }
        paused_rows = [
            {
                "id": str(v.get("pid") or ""),
                "pid": int(v.get("pid") or 0),
                "name": str(v.get("name") or ""),
                "rssMb": float(v.get("rssMb") or 0.0),
                "frozenAt": float(v.get("frozenAt") or 0.0),
            }
            for v in self.frozen.values()
        ]
        top_rows = [
            {
                **r,
                "id": str(r.get("id") or r.get("pid") or ""),
                "stopped": int(r.get("pid") or 0) in self.frozen,
                "pausedByGuard": int(r.get("pid") or 0) in self.frozen,
            }
            for r in p_list
        ]
        if alert_obj:
            self._seq = getattr(self, "_seq", 0) + 1
        seq = getattr(self, "_seq", 0)
        return {
            "kind": "resource_guard",
            "seq": seq,
            "alert": bool(alert_obj),
            "title": str(alert_obj["title"]) if alert_obj else "",
            "message": str(alert_obj["message"]) if alert_obj else "",
            "alertInfo": alert_obj,
            "memAvailMb": avail,
            "memTotalMb": total_mb,
            "cpuTempC": float(t.get("cpuTemp") if t.get("cpuTemp") is not None else t.get("maxC", -1.0)),
            "gpuTempC": float(t.get("gpuTemp") if t.get("gpuTemp") is not None else -1.0),
            "memory": m,
            "thermals": t,
            "processes": top_rows,
            "topProcesses": top_rows,
            "pausedPids": paused_rows,
            "frozenProcesses": paused_rows,
        }
