# SPDX-License-Identifier: GPL-3.0-or-later
"""Prayer schedule, animated reaction GIFs/emoji picker, AI telemetry, football scores, and per-app audio."""
from __future__ import annotations

import contextlib
from datetime import date as _date, datetime as _dt, timedelta as _td
import json
import math
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import time
from typing import Any
import urllib.parse
import urllib.request

from .win_audio import WinAudioBackend
from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, app_data_dir, cache_dir, resolve_bin, state_dir

HOME = Path.home()
_AUDIO_ROUTES_STATE_PATH = state_dir() / "audio_routes.json"
_FOOTBALL_CACHE: dict[str, Any] = {"ts": 0.0, "data": None}
_CC_APPS_CACHE: dict[str, Any] = {"ts": 0.0, "items": []}


def _load_json_dict(path: Path) -> dict[str, Any]:
    if not path.is_file():
        return {}
    try:
        d = json.loads(path.read_text(encoding="utf-8"))
        return d if isinstance(d, dict) else {}
    except Exception:
        return {}


def _save_json_dict(path: Path, data: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    os.replace(tmp, path)


# ---------------------------------------------------------------------------
# Emoji / Sticker / Animated GIF89a Picker
# ---------------------------------------------------------------------------

def _emoji_runtime_dir() -> Path:
    d = cache_dir() / "emoji"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _gif_lzw_encode(indices: bytes, min_code_size: int = 4) -> bytes:
    clear_code = 1 << min_code_size
    eoi_code = clear_code + 1
    code_size = min_code_size + 1
    bit_buf = 0
    bit_count = 0
    out = bytearray()

    def emit(code: int) -> None:
        nonlocal bit_buf, bit_count
        bit_buf |= (code & ((1 << code_size) - 1)) << bit_count
        bit_count += code_size
        while bit_count >= 8:
            out.append(bit_buf & 0xFF)
            bit_buf >>= 8
            bit_count -= 8

    emit(clear_code)
    since_clear = 0
    max_before_clear = (1 << code_size) - eoi_code - 2
    for px in indices:
        emit(px & 0x0F)
        since_clear += 1
        if since_clear >= max_before_clear:
            emit(clear_code)
            since_clear = 0
    emit(eoi_code)
    if bit_count > 0:
        out.append(bit_buf & 0xFF)

    blocks = bytearray([min_code_size])
    for i in range(0, len(out), 255):
        chunk = out[i : i + 255]
        blocks.append(len(chunk))
        blocks.extend(chunk)
    blocks.append(0)
    return bytes(blocks)


def _encode_gif89a(width: int, height: int, palette: list[tuple[int, int, int]], frames: list[bytes], delay_cs: int = 9) -> bytes:
    buf = bytearray(b"GIF89a")
    buf.extend(width.to_bytes(2, "little"))
    buf.extend(height.to_bytes(2, "little"))
    buf.append(0xF3)
    buf.extend((0, 0))
    for idx in range(16):
        r, g, b = palette[idx] if idx < len(palette) else (0, 0, 0)
        buf.extend((r & 0xFF, g & 0xFF, b & 0xFF))
    buf.extend(b"\x21\xFF\x0BNETSCAPE2.0\x03\x01\x00\x00\x00")
    for frame in frames:
        buf.extend(b"\x21\xF9\x04\x04")
        buf.extend(delay_cs.to_bytes(2, "little"))
        buf.extend(b"\x00\x00\x2C")
        buf.extend((0).to_bytes(2, "little"))
        buf.extend((0).to_bytes(2, "little"))
        buf.extend(width.to_bytes(2, "little"))
        buf.extend(height.to_bytes(2, "little"))
        buf.append(0x00)
        buf.extend(_gif_lzw_encode(frame, 4))
    buf.append(0x3B)
    return bytes(buf)


def _hex_to_rgb(color_hex: str, fallback: tuple[int, int, int] = (240, 195, 109)) -> tuple[int, int, int]:
    cleaned = color_hex.strip().lstrip("#")
    if len(cleaned) == 8:
        cleaned = cleaned[2:]
    if len(cleaned) != 6:
        return fallback
    try:
        return (int(cleaned[0:2], 16), int(cleaned[2:4], 16), int(cleaned[4:6], 16))
    except ValueError:
        return fallback


def _build_reaction_gif(gif_id: str, accent_hex: str) -> bytes:
    w, h = 72, 72
    acc = _hex_to_rgb(accent_hex)
    dim = (max(18, acc[0] // 3), max(18, acc[1] // 3), max(22, acc[2] // 3))
    glow = (min(255, acc[0] + 45), min(255, acc[1] + 45), min(255, acc[2] + 45))
    palette = [
        (10, 12, 16), (18, 21, 28), (36, 40, 52), acc, glow, dim,
        (255, 255, 255), (255, 90, 95), (255, 214, 10), (100, 210, 255), (48, 209, 88), (255, 159, 10),
    ]
    frames: list[bytes] = []
    cx, cy = w / 2.0, h / 2.0
    for f in range(8):
        phase = (f / 8.0) * 2.0 * math.pi
        pulse = 1.0 + 0.14 * math.sin(phase)
        bob_y = -4.0 * math.sin(phase)
        px = bytearray(w * h)
        for y in range(h):
            for x in range(w):
                dx, dy = abs(x - cx + 0.5), abs(y - cy + 0.5)
                in_card = dx < 32 and dy < 32 and not (dx > 24 and dy > 24 and (dx - 24) ** 2 + (dy - 24) ** 2 > 64)
                if not in_card:
                    continue
                on_edge = dx > 30.2 or dy > 30.2 or (dx > 24 and dy > 24 and (dx - 24) ** 2 + (dy - 24) ** 2 > 48)
                col = 2 if on_edge else 1
                rx, ry = (x - cx) / pulse, (y - (cy + bob_y)) / pulse
                dist = math.hypot(rx, ry)
                if 19 < dist < 24 and col == 1:
                    col = 5
                if gif_id == "heart":
                    hx, hy = rx / 13.0, -(ry - 2.0) / 13.0
                    if (hx * hx + hy * hy - 1.0) ** 3 - (hx * hx) * (hy ** 3) <= 0.0:
                        col = 4 if (hx < -0.2 and hy > 0.2) else 7
                elif gif_id == "fire":
                    ny = (y - cy - 10) / 22.0
                    sway = 3.5 * math.sin(phase + y * 0.15)
                    fw = max(0.0, 14.0 * (1.0 - max(0.0, -ny)))
                    if -1.0 <= ny <= 0.45 and abs(x - cx - sway) < fw:
                        col = 8 if dist < 9 else 11
                elif gif_id in ("star", "party"):
                    ang = math.atan2(ry, rx) + (phase * 0.5 if gif_id == "star" else 0.0)
                    rad = 15.0 + 6.0 * math.cos(5.0 * ang)
                    if dist <= rad * 0.72:
                        col = 8 if dist < rad * 0.4 else 3
                    if gif_id == "party":
                        for p in range(6):
                            pa = phase + p * 1.05
                            if math.hypot(x - (cx + 21.0 * math.cos(pa)), y - (cy + 21.0 * math.sin(pa))) < 2.6:
                                col = 6 + (p % 5)
                elif gif_id == "rocket":
                    ry_r = y - (cy - 6.0 * ((f % 8) / 4.0 - 1.0))
                    if abs(x - cx) < 6.0 and -14.0 <= ry_r <= 8.0:
                        col = 6 if abs(x - cx) < 3.0 else 9
                    elif -20.0 <= ry_r < -14.0 and abs(x - cx) < (20.0 + ry_r):
                        col = 7
                    elif 8.0 < ry_r <= 18.0 and abs(x - cx) < (5.0 + 2.0 * math.sin(phase)):
                        col = 11 if ry_r < 14.0 else 8
                elif gif_id == "100":
                    if abs(ry) < 9 and (-16 <= rx <= -12 or (-8 <= rx <= 2 and (abs(abs(rx + 3) - 3.5) < 1.8 or abs(ry) > 6.5)) or (6 <= rx <= 16 and (abs(abs(rx - 11) - 3.5) < 1.8 or abs(ry) > 6.5))):
                        col = 7
                else:
                    if dist < 16.5:
                        col = 8 if gif_id in ("lol", "clap") else 3
                        if (abs(rx + 5.5) < 2.2 or abs(rx - 5.5) < 2.2) and abs(ry + 3.5) < 2.2:
                            col = 1
                        elif 2.5 < ry < 9.5 and abs(rx) < 8.0 and dist < 12.0:
                            col = 6 if gif_id == "lol" else 1
                px[y * w + x] = col
        frames.append(bytes(px))
    return _encode_gif89a(w, h, palette, frames, delay_cs=9)


def _qt_clipboard_copy_text(text: str) -> bool:
    with contextlib.suppress(Exception):
        from PySide6.QtGui import QGuiApplication

        app = QGuiApplication.instance()
        if app is not None:
            app.clipboard().setText(text)
            return True
    if IS_WINDOWS:
        with contextlib.suppress(Exception):
            ps = resolve_bin("powershell")
            encoded = json.dumps(text, ensure_ascii=False)
            subprocess.run(
                [ps, "-NoProfile", "-STA", "-Command", f"Set-Clipboard -Value {encoded}"],
                capture_output=True,
                timeout=3,
                creationflags=CREATE_NO_WINDOW,
            )
            return True
    return False


def _win_copy_file_to_clipboard(path: Path, is_image: bool = False) -> bool:
    """Copy a PNG image (native image + file drop) or GIF file onto Windows clipboard via STA PowerShell."""
    if not IS_WINDOWS:
        # Inside local PySide6 offscreen or Qt GUI host, set QMimeData URL
        with contextlib.suppress(Exception):
            from PySide6.QtCore import QMimeData, QUrl
            from PySide6.QtGui import QGuiApplication, QImage

            app = QGuiApplication.instance()
            if app is not None:
                mime = QMimeData()
                mime.setUrls([QUrl.fromLocalFile(str(path))])
                if is_image:
                    img = QImage(str(path))
                    if not img.isNull():
                        mime.setImageData(img)
                app.clipboard().setMimeData(mime)
                return True
        return path.is_file()
    ps = resolve_bin("powershell")
    escaped = str(path).replace("'", "''")
    if is_image and path.suffix.lower() == ".png":
        script = (
            "Add-Type -AssemblyName System.Windows.Forms,System.Drawing; "
            f"$d = New-Object System.Windows.Forms.DataObject; "
            f"$img = [System.Drawing.Image]::FromFile('{escaped}'); "
            "$d.SetImage($img); "
            f"$sc = New-Object System.Collections.Specialized.StringCollection; $sc.Add('{escaped}'); "
            "$d.SetFileDropList($sc); "
            "[System.Windows.Forms.Clipboard]::SetDataObject($d, $true)"
        )
    else:
        script = (
            "Add-Type -AssemblyName System.Windows.Forms; "
            f"$sc = New-Object System.Collections.Specialized.StringCollection; $sc.Add('{escaped}'); "
            "[System.Windows.Forms.Clipboard]::SetFileDropList($sc)"
        )
    try:
        proc = subprocess.run(
            [ps, "-NoProfile", "-STA", "-Command", script],
            capture_output=True,
            timeout=4,
            creationflags=CREATE_NO_WINDOW,
        )
        return proc.returncode == 0
    except Exception:
        return False


def emoji_picker_action(operation: str, raw_payload: str) -> dict[str, Any]:
    try:
        payload = json.loads(raw_payload) if raw_payload else {}
    except Exception:
        payload = {}
    if not isinstance(payload, dict):
        payload = {}
    runtime_dir = _emoji_runtime_dir()
    if operation == "prepare_dir":
        return {"dir": str(runtime_dir)}
    if operation == "copy_text":
        text = str(payload.get("text") or "")
        if not text or len(text) > 4096:
            raise ValueError("Geçersiz emoji/metin.")
        if not _qt_clipboard_copy_text(text):
            raise ValueError("Panoya kopyalanamadı.")
        return {"message": "Panoya kopyalandı."}
    if operation == "copy_png":
        raw_path = str(payload.get("path") or "").strip()
        target = Path(raw_path).resolve()
        if not raw_path or not target.is_relative_to(runtime_dir.resolve()) or not target.is_file():
            raise ValueError("Geçersiz sticker yolu.")
        if not _win_copy_file_to_clipboard(target, is_image=True):
            raise ValueError("Sticker panoya kopyalanamadı.")
        return {"message": "Sticker panoya kopyalandı."}
    if operation == "copy_gif":
        gif_id = re.sub(r"[^a-z0-9_-]", "", str(payload.get("id") or "party").lower()) or "party"
        accent = str(payload.get("accent") or "#f0c36d")
        gif_path = runtime_dir / f"reaction_{gif_id}.gif"
        gif_path.write_bytes(_build_reaction_gif(gif_id, accent))
        if not _win_copy_file_to_clipboard(gif_path, is_image=False):
            raise ValueError("GIF panoya kopyalanamadı.")
        return {"message": "GIF panoya kopyalandı."}
    raise ValueError("Desteklenmeyen emoji işlemi.")


# ---------------------------------------------------------------------------
# Prayer Schedule (Diyanet / Aladhan + Offline Astronomical Fallback)
# ---------------------------------------------------------------------------

def _compute_offline_prayer_times(day_date: Any, lat: float, lon: float, tz_hours: float) -> dict[str, str]:
    d = day_date if isinstance(day_date, _date) else _date.fromisoformat(str(day_date))
    n = (d - _date(2000, 1, 1)).days + 0.5 - lon / 360.0
    g = math.radians((357.529 + 0.98560028 * n) % 360.0)
    q = (280.459 + 0.98564736 * n) % 360.0
    L = math.radians((q + 1.915 * math.sin(g) + 0.020 * math.sin(2.0 * g)) % 360.0)
    e = math.radians(23.439 - 0.00000036 * n)
    ra_deg = math.degrees(math.atan2(math.cos(e) * math.sin(L), math.cos(L))) % 360.0
    eq_t_min = 4.0 * ((q - ra_deg + 180.0) % 360.0 - 180.0)
    decl = math.asin(math.sin(e) * math.sin(L))
    lat_r = math.radians(lat)
    noon_hours = 12.0 + tz_hours - lon / 15.0 - eq_t_min / 60.0

    def _hour_angle(alt_deg: float) -> float:
        cos_ha = (math.sin(math.radians(alt_deg)) - math.sin(lat_r) * math.sin(decl)) / max(1e-6, math.cos(lat_r) * math.cos(decl))
        return math.degrees(math.acos(max(-0.9999, min(0.9999, cos_ha)))) / 15.0

    def _fmt(hours: float) -> str:
        total_min = int(round((hours % 24.0) * 60.0)) % (24 * 60)
        return f"{total_min // 60:02d}:{total_min % 60:02d}"

    return {
        "Fajr": _fmt(noon_hours - _hour_angle(-18.0)),
        "Sunrise": _fmt(noon_hours - _hour_angle(-0.833)),
        "Dhuhr": _fmt(noon_hours + 3.0 / 60.0),
        "Asr": _fmt(noon_hours + _hour_angle(math.degrees(math.atan(1.0 / (1.0 + math.tan(abs(lat_r - decl))))))),
        "Maghrib": _fmt(noon_hours + _hour_angle(-0.833) + 4.0 / 60.0),
        "Isha": _fmt(noon_hours + _hour_angle(-17.0)),
    }


def _clean_hhmm(raw: str) -> str:
    m = re.search(r"(\d{1,2}):(\d{2})", str(raw or ""))
    return f"{int(m.group(1)):02d}:{int(m.group(2)):02d}" if m else ""


def _ensure_month_calendar(cache: dict[str, Any], year: int, month: int, lat: float, lon: float, *, offline_only: bool = False) -> tuple[dict[str, dict[str, str]], str, bool]:
    cache_key = f"{year:04d}-{month:02d}|{lat:.3f}|{lon:.3f}|13"
    entry = cache.get(cache_key)
    if isinstance(entry, dict) and isinstance(entry.get("days"), dict) and entry["days"]:
        return entry["days"], str(entry.get("source") or "Diyanet (Aladhan)"), False
    if offline_only:
        return {}, "Astronomik hesap (çevrimdışı)", False
    params = urllib.parse.urlencode({"latitude": f"{lat:.4f}", "longitude": f"{lon:.4f}", "method": 13})
    url = f"https://api.aladhan.com/v1/calendar/{year}/{month}?{params}"
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "DynamicIslandPrayerBot/1.0"})
        with urllib.request.urlopen(req, timeout=5.0) as resp:
            payload = json.loads(resp.read(2 * 1024 * 1024).decode("utf-8", "replace"))
        days_map: dict[str, dict[str, str]] = {}
        for item in payload.get("data") or []:
            greg = (item.get("date") or {}).get("gregorian") or {}
            iso_raw = str(greg.get("date") or "")
            timings = item.get("timings") or {}
            if len(iso_raw) == 10 and iso_raw[2] == "-":
                dd, mm, yyyy = iso_raw.split("-")
                iso_key = f"{yyyy}-{mm}-{dd}"
                days_map[iso_key] = {k: _clean_hhmm(timings.get(k, "")) for k in ("Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha")}
        if days_map:
            cache[cache_key] = {"source": "Diyanet (Aladhan)", "days": days_map, "fetchedAt": int(time.time())}
            return days_map, "Diyanet (Aladhan)", True
    except Exception:
        pass
    return {}, "Astronomik hesap (çevrimdışı)", False


def _day_slots(day_date: _date, timings: dict[str, str], tz_info: Any) -> list[dict[str, Any]]:
    defs = [
        ("Fajr", "Sabah", "Sabah'a", True),
        ("Sunrise", "Güneş", "Güneş'e", False),
        ("Dhuhr", "Öğle", "Öğle'ye", True),
        ("Asr", "İkindi", "İkindi'ye", True),
        ("Maghrib", "Akşam", "Akşam'a", True),
        ("Isha", "Yatsı", "Yatsı'ya", True),
    ]
    out = []
    iso = day_date.isoformat()
    for pid, label, dative, req_flag in defs:
        hhmm = timings.get(pid) or "00:00"
        hh, mm = map(int, hhmm.split(":"))
        dt_obj = _dt(day_date.year, day_date.month, day_date.day, hh, mm, tzinfo=tz_info)
        out.append({
            "id": pid,
            "label": label,
            "dative": dative,
            "required": req_flag,
            "key": f"{iso}:{pid}",
            "date": iso,
            "time": hhmm,
            "startMs": int(dt_obj.timestamp() * 1000),
        })
    return out


def prayer_status(raw: str = "{}") -> dict[str, Any]:
    try:
        req = json.loads(raw or "{}") if raw else {}
    except Exception:
        req = {}
    lat = float(req.get("lat", 41.0082) or 41.0082)
    lon = float(req.get("lon", 28.9784) or 28.9784)
    city = str(req.get("city") or "İstanbul").strip() or "İstanbul"
    approach_min = max(5, min(120, int(req.get("approachMinutes", 20) or 20)))
    standby_window_sec = max(30, min(900, int(req.get("standbyWindowSec", 300) or 300)))
    offline_only = bool(req.get("offlineOnly", False))
    now_ms = int(float(req["nowMs"])) if req.get("nowMs") not in (None, "") else int(time.time() * 1000)
    now_dt = _dt.fromtimestamp(now_ms / 1000.0).astimezone()
    tz_info = now_dt.tzinfo
    tz_hours = (now_dt.utcoffset().total_seconds() / 3600.0) if now_dt.utcoffset() is not None else 3.0

    pdir = state_dir() / "prayer"
    state_path = Path(str(req["statePath"])) if req.get("statePath") else (pdir / "prayer-state.json")
    cache_path = Path(str(req["cachePath"])) if req.get("cachePath") else (pdir / "prayer-times-cache.json")
    state = _load_json_dict(state_path)
    completed = [str(x) for x in (state.get("completedKeys") or []) if x]
    standby_shown = [str(x) for x in (state.get("standbyShownKeys") or []) if x]
    tracking_since_ms = int(state.get("trackingSinceMs") or now_ms)
    if not state.get("trackingSinceMs"):
        state.update({"trackingSinceMs": tracking_since_ms, "completedKeys": completed, "standbyShownKeys": standby_shown})
        _save_json_dict(state_path, state)

    cache = _load_json_dict(cache_path)
    cache_dirty = False
    today = now_dt.date()
    day_list = [today - _td(days=1), today, today + _td(days=1)]
    month_cache: dict[tuple[int, int], tuple[dict[str, dict[str, str]], str]] = {}
    source_name = "Astronomik hesap (çevrimdışı)"
    all_slots: list[dict[str, Any]] = []
    today_all_slots: list[dict[str, Any]] = []
    for d in day_list:
        ym = (d.year, d.month)
        if ym not in month_cache:
            days_map, src, changed = _ensure_month_calendar(cache, d.year, d.month, lat, lon, offline_only=offline_only)
            month_cache[ym] = (days_map, src)
            cache_dirty = cache_dirty or changed
        days_map, src = month_cache[ym]
        timings = days_map.get(d.isoformat()) or _compute_offline_prayer_times(d, lat, lon, tz_hours)
        if d == today and d.isoformat() in days_map:
            source_name = src
        slots = _day_slots(d, timings, tz_info)
        all_slots.extend(slots)
        if d == today:
            today_all_slots = slots
    if cache_dirty:
        _save_json_dict(cache_path, cache)

    all_slots.sort(key=lambda s: s["startMs"])
    for idx, sl in enumerate(all_slots):
        sl["endMs"] = all_slots[idx + 1]["startMs"] if idx + 1 < len(all_slots) else (sl["startMs"] + 6 * 3600 * 1000)

    fard_slots = [s for s in all_slots if s["required"]]
    completed_set = set(completed)
    standby_set = set(standby_shown)

    current_slot = None
    next_slot = None
    for sl in all_slots:
        if sl["startMs"] <= now_ms < sl["endMs"]:
            current_slot = sl
        elif sl["startMs"] > now_ms and next_slot is None:
            next_slot = sl

    pending_slots = [
        s for s in fard_slots
        if s["startMs"] <= now_ms and s["endMs"] > tracking_since_ms - 18 * 3600 * 1000 and s["key"] not in completed_set
        and s["startMs"] >= now_ms - 24 * 3600 * 1000
    ]
    primary_pending = pending_slots[-1] if pending_slots else None
    overdue_hours = max(0, (now_ms - primary_pending["startMs"]) // 3600000) if primary_pending else 0
    overdue_minutes = max(0, (now_ms - primary_pending["startMs"]) // 60000) if primary_pending else 0
    seconds_to_next = max(0, int((next_slot["startMs"] - now_ms) // 1000)) if next_slot else 0
    approaching = bool(next_slot and seconds_to_next <= approach_min * 60)

    should_trigger_standby = False
    standby_key = standby_label = standby_time = ""
    if current_slot and current_slot["required"]:
        if 0 <= (now_ms - current_slot["startMs"]) <= standby_window_sec * 1000 and current_slot["key"] not in standby_set:
            should_trigger_standby = True
            standby_key, standby_label, standby_time = current_slot["key"], current_slot["label"], current_slot["time"]

    schedule_out = [
        {
            **s,
            "passed": s["startMs"] <= now_ms,
            "active": bool(current_slot and current_slot["key"] == s["key"]),
            "next": bool(next_slot and next_slot["key"] == s["key"]),
            "done": bool(s["required"] and s["key"] in completed_set),
        }
        for s in today_all_slots
    ]
    return {
        "ok": True,
        "city": city,
        "source": source_name,
        "today": today.isoformat(),
        "nowMs": now_ms,
        "trackingSinceMs": tracking_since_ms,
        "approachMinutes": approach_min,
        "standbyWindowSec": standby_window_sec,
        "completedKeys": completed[-30:],
        "standbyShownKeys": standby_shown[-30:],
        "currentPrayer": current_slot,
        "nextPrayer": next_slot,
        "primaryPending": primary_pending,
        "pendingCount": len(pending_slots),
        "pendingKeys": [s["key"] for s in pending_slots],
        "overdueHours": overdue_hours,
        "overdueMinutes": overdue_minutes,
        "secondsToNext": seconds_to_next,
        "approaching": approaching,
        "shouldTriggerStandby": should_trigger_standby,
        "standbyKey": standby_key,
        "standbyLabel": standby_label,
        "standbyTime": standby_time,
        "schedule": schedule_out,
        "fardSchedule": [s for s in fard_slots if s["startMs"] >= now_ms - 18 * 3600 * 1000],
    }


def _mutate_prayer_state(raw: str, field: str, add: bool) -> dict[str, Any]:
    req = json.loads(raw or "{}") if raw else {}
    key = str(req.get("key") or "").strip()
    pdir = state_dir() / "prayer"
    state_path = Path(str(req["statePath"])) if req.get("statePath") else (pdir / "prayer-state.json")
    state = _load_json_dict(state_path)
    arr = [str(x) for x in (state.get(field) or []) if x]
    if key:
        if add and key not in arr:
            arr.append(key)
        elif not add:
            arr = [x for x in arr if x != key]
    state[field] = arr[-60:]
    _save_json_dict(state_path, state)
    return prayer_status(raw)


def prayer_reset_today(raw: str = "{}") -> dict[str, Any]:
    req = json.loads(raw or "{}") if raw else {}
    pdir = state_dir() / "prayer"
    state_path = Path(str(req["statePath"])) if req.get("statePath") else (pdir / "prayer-state.json")
    today_prefix = _date.today().isoformat() + ":"
    state = _load_json_dict(state_path)
    state["completedKeys"] = [k for k in (state.get("completedKeys") or []) if not str(k).startswith(today_prefix)]
    _save_json_dict(state_path, state)
    return prayer_status(raw)


# ---------------------------------------------------------------------------
# AI Telemetry & Agent Status + Control Center Widgets
# ---------------------------------------------------------------------------

def _fmt_duration_short(sec: int) -> str:
    sec = max(0, int(sec))
    h, m = sec // 3600, (sec % 3600) // 60
    return f"{h}sa {m}dk" if h > 0 else f"{m}dk"


def _claude_5h_telemetry(now_ts: float) -> dict[str, Any]:
    projects_dir = HOME / ".claude/projects"
    installed = (HOME / ".claude").exists()
    active_sessions = 0
    recent_msgs = 0
    oldest_recent = 0.0
    if projects_dir.is_dir():
        cutoff = now_ts - 5 * 3600
        files = sorted(projects_dir.glob("*/*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)[:18]
        for fp in files:
            with contextlib.suppress(OSError):
                st = fp.stat()
                if (now_ts - st.st_mtime) < 120:
                    active_sessions += 1
                if st.st_mtime >= cutoff:
                    for line in fp.read_text(encoding="utf-8", errors="replace").splitlines()[-80:]:
                        if '"type":"assistant"' in line or '"type": "assistant"' in line:
                            recent_msgs += 1
                            oldest_recent = st.st_mtime if not oldest_recent else min(oldest_recent, st.st_mtime)
    rem_sec = max(0, int((oldest_recent + 5 * 3600) - now_ts)) if oldest_recent > 0 else 5 * 3600
    used_pct = min(100, int(round((recent_msgs / 45.0) * 100))) if recent_msgs > 0 else 0
    return {
        "id": "claude_5h",
        "installed": installed,
        "active": active_sessions > 0,
        "usedPercent": used_pct,
        "remainingPercent": max(0, 100 - used_pct),
        "remainingSec": rem_sec,
        "remainingText": _fmt_duration_short(rem_sec),
        "statusText": f"~%{max(0, 100 - used_pct)} kaldı · {_fmt_duration_short(rem_sec)}" if installed else "Kurulu değil",
    }


def _codex_5h_telemetry(now_ts: float) -> dict[str, Any]:
    db_path = HOME / ".codex/state_5.sqlite"
    installed = (HOME / ".codex").exists()
    tokens_5h = 0
    if db_path.is_file():
        with contextlib.suppress(Exception):
            con = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True, timeout=0.6)
            row = con.execute("SELECT COALESCE(SUM(tokens_used),0) FROM threads WHERE updated_at >= ?", (int(now_ts - 5 * 3600),)).fetchone()
            tokens_5h = int((row or [0])[0] or 0)
            con.close()
    used_pct = min(100, int(round((tokens_5h / 2500000.0) * 100))) if tokens_5h > 0 else 0
    return {
        "id": "codex_5h",
        "installed": installed,
        "active": False,
        "usedPercent": used_pct,
        "remainingPercent": max(0, 100 - used_pct),
        "statusText": f"~%{max(0, 100 - used_pct)} kaldı" if installed else "Kurulu değil",
    }


def _ollama_telemetry() -> dict[str, Any]:
    running = False
    models: list[str] = []
    with contextlib.suppress(Exception):
        with urllib.request.urlopen("http://127.0.0.1:11434/api/tags", timeout=0.8) as resp:
            if resp.status == 200:
                running = True
                data = json.loads(resp.read(128 * 1024).decode("utf-8", "replace"))
                models = [str(m.get("name") or "") for m in (data.get("models") or [])[:12] if m.get("name")]
    return {
        "id": "ollama",
        "installed": running or (HOME / ".ollama").exists(),
        "running": running,
        "modelCount": len(models),
        "models": models,
        "statusText": f"{len(models)} model aktif" if running else "Kapalı",
    }


def ai_agent_status() -> dict[str, Any]:
    now_ts = time.time()
    c = _claude_5h_telemetry(now_ts)
    ol = _ollama_telemetry()
    agents = []
    try:
        import psutil

        for p in psutil.process_iter(["pid", "name"]):
            nm = (p.info.get("name") or "").lower()
            if "claude" in nm:
                agents.append({"name": "Claude Code", "status": "running", "pid": p.info["pid"]})
            elif "codex" in nm:
                agents.append({"name": "Codex", "status": "running", "pid": p.info["pid"]})
            elif "ollama" in nm:
                agents.append({"name": "Ollama", "status": "running", "pid": p.info["pid"]})
    except Exception:
        pass
    return {
        "running": len(agents) > 0 or ol["running"],
        "agents": agents[:6],
        "claude": c,
        "ollama": ol,
    }


def cc_widgets_status(apps_entries: dict[str, dict[str, Any]] | None = None) -> dict[str, Any]:
    now_ts = time.time()
    if apps_entries is not None and ((now_ts - float(_CC_APPS_CACHE["ts"])) > 45.0 or not _CC_APPS_CACHE["items"]):
        compact = [
            {
                "id": "desktop:" + str(a["id"]),
                "desktopId": str(a["id"]),
                "title": str(a["title"]),
                "subtitle": str(a.get("subtitle") or ""),
                "icon": str(a.get("icon") or "application-x-executable"),
                "search": str(a.get("search") or ""),
            }
            for a in sorted(apps_entries.values(), key=lambda it: it["title"].casefold())[:120]
        ]
        _CC_APPS_CACHE["items"] = compact
        _CC_APPS_CACHE["ts"] = now_ts
    return {
        "kind": "cc_widgets",
        "services": {
            "claude_5h": _claude_5h_telemetry(now_ts),
            "codex_5h": _codex_5h_telemetry(now_ts),
            "ollama": _ollama_telemetry(),
        },
        "apps": _CC_APPS_CACHE["items"],
    }


# ---------------------------------------------------------------------------
# Football Live Scoreboard (ESPN Public API)
# ---------------------------------------------------------------------------

def football(raw: str = "") -> dict[str, Any]:
    now = time.time()
    if _FOOTBALL_CACHE["data"] and (now - _FOOTBALL_CACHE["ts"]) < 45.0:
        return _FOOTBALL_CACHE["data"]
    leagues = [
        ("tur.1", "Süper Lig"),
        ("uefa.champions", "Şampiyonlar Ligi"),
        ("eng.1", "Premier League"),
    ]
    matches: list[dict[str, Any]] = []
    for code, lname in leagues:
        with contextlib.suppress(Exception):
            url = f"https://site.api.espn.com/apis/site/v2/sports/soccer/{code}/scoreboard"
            req = urllib.request.Request(url, headers={"User-Agent": "EfonDynamicIsland/1.0"})
            with urllib.request.urlopen(req, timeout=4.5) as resp:
                data = json.loads(resp.read(512 * 1024).decode("utf-8", "replace"))
            for ev in (data.get("events") or [])[:8]:
                comp = ((ev.get("competitions") or [{}])[0]) or {}
                comps = comp.get("competitors") or []
                if len(comps) < 2:
                    continue
                home = next((c for c in comps if c.get("homeAway") == "home"), comps[0])
                away = next((c for c in comps if c.get("homeAway") == "away"), comps[1])
                st = ((comp.get("status") or {}).get("type") or {})
                matches.append({
                    "id": str(ev.get("id") or ""),
                    "league": lname,
                    "home": str((home.get("team") or {}).get("shortDisplayName") or ""),
                    "away": str((away.get("team") or {}).get("shortDisplayName") or ""),
                    "homeScore": str(home.get("score") or "0"),
                    "awayScore": str(away.get("score") or "0"),
                    "state": str(st.get("state") or "pre"),
                    "clock": str(((comp.get("status") or {}).get("displayClock")) or st.get("shortDetail") or ""),
                })
    res = {"matches": matches[:12], "items": matches[:12], "updatedAt": now}
    _FOOTBALL_CACHE.update({"ts": now, "data": res})
    return res


# ---------------------------------------------------------------------------
# Per-App Windows Core Audio Mixer
# ---------------------------------------------------------------------------

def audio_apps(raw: str = "{}") -> dict[str, Any]:
    backend = WinAudioBackend()
    sessions = backend.list_sessions()
    saved_routes = _load_json_dict(_AUDIO_ROUTES_STATE_PATH)
    items: list[dict[str, Any]] = []
    for s in sessions:
        app_id = str(s.get("id") or s.get("pid") or "")
        label = str(s.get("title") or s.get("name") or "App")
        items.append({
            "id": app_id,
            "pid": int(s.get("pid") or 0),
            "label": label,
            "appName": label,
            "binary": str(s.get("name") or ""),
            "routeKeys": [app_id, label],
            "icon": f"image://winicon/{s.get('name', 'app')}" if IS_WINDOWS else "audio-x-generic",
            "active": True,
            "running": True,
            "volumePercent": int(s.get("volumePercent", 100)),
            "muted": bool(s.get("muted", False)),
            "targetSinkName": "default",
            "pinnedSinkName": str((saved_routes.get(app_id) or {}).get("sinkName") or ""),
        })
    return {"items": items, "routes": saved_routes, "savedRoutes": saved_routes, "defaultSink": "default", "count": len(items)}


def audio_set_app_props(raw: str) -> dict[str, Any]:
    req = json.loads(raw or "{}") if raw else {}
    keys = [str(k) for k in (req.get("routeKeys") or []) if str(k)]
    app_id = str(req.get("id") or (keys[0] if keys else "") or "")
    vol_pct = req.get("volumePercent")
    muted = req.get("muted")
    backend = WinAudioBackend()
    for s in backend.list_sessions():
        sid = str(s.get("id") or s.get("pid") or "")
        if sid == app_id or str(s.get("title") or "") in keys or str(s.get("name") or "") in keys:
            if vol_pct is not None:
                backend.set_session_volume(sid, percent=int(vol_pct))
            if muted is not None:
                cur_m = bool(s.get("muted", False))
                if bool(muted) != cur_m:
                    backend.set_session_volume(sid, toggle_mute=True)
    return audio_apps(raw)


def audio_route_app(raw: str) -> dict[str, Any]:
    req = json.loads(raw or "{}") if raw else {}
    cid = str(req.get("id") or "").strip()
    sink = str(req.get("sinkName") or "").strip()
    saved = _load_json_dict(_AUDIO_ROUTES_STATE_PATH)
    if cid:
        if sink:
            saved[cid] = {"sinkName": sink}
        else:
            saved.pop(cid, None)
        _save_json_dict(_AUDIO_ROUTES_STATE_PATH, saved)
    return audio_apps(raw)
