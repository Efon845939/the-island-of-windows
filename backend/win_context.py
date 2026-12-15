# SPDX-License-Identifier: GPL-3.0-or-later
"""Windows active-window, fullscreen, game, and meeting context tracker (replaces KWin efon-island-context)."""
from __future__ import annotations
import ctypes
from ctypes import wintypes
import os
from pathlib import Path
import re
import time

from .win_paths import IS_WINDOWS

_BROWSER_EXES = frozenset({
    "chrome", "msedge", "firefox", "brave", "opera", "vivaldi", "zen", "floorp", "librewolf", "waterfox",
})
_NON_GAME_EXES = _BROWSER_EXES | frozenset({
    "explorer", "shellexperiencehost", "searchhost", "startmenuexperiencehost", "lockapp",
    "dwm", "taskmgr", "applicationframehost", "systemsettings", "cmd", "powershell",
    "pwsh", "windowsterminal", "conhost", "code", "pycharm64", "devenv", "vlc", "mpv",
    "mpc-hc64", "potplayermini64", "spotify", "discord", "telegram", "whatsapp",
    "zoom", "ms-teams", "teams", "obs64", "python", "pythonw", "efondynamicisland",
})
_GAME_EXES_RE = re.compile(
    r"^(?:robloxplayerbeta|valorant-win64-shipping|cs2|csgo|dota2|gta5|rdr2|eldenring|"
    r"cyberpunk2077|witcher3|minecraft|javaw|fortniteclient-win64-shipping|"
    r"league of legends|overwatch|apex|r5apex|helldivers2|baldur|bg3|"
    r"palworld|stardew valley|terraria|hollow_knight|hades|celeste|osu!|"
    r"retroarch|dolphin|rpcs3|pcsx2|yuzu|ryujinx)$",
    re.I,
)
_MEDIA_TITLE_EXCLUDE_RE = re.compile(
    r"(?:[-–—|]\s*(?:youtube|twitch|netflix|spotify|soundcloud|prime video|disney\+|crunchyroll)\b)",
    re.I,
)
_SHARE_RX = re.compile(
    r"\bsharing indicator\b|webrtc indicator|is sharing (?:a |your )?(?:screen|window|tab)|"
    r"payla[sş][ıi]m g[oö]stergesi|ekran(?:[ıi]n[ıi]z[ıi])? payla[sş]",
    re.I,
)


def classify_windows_meeting(windows: list[dict[str, object]], active_hwnd: int = 0) -> dict[str, object]:
    """Classify active meeting windows cleanly while rejecting YouTube/media playback tabs."""
    found = None
    found_rank = 99
    passive = None
    passive_rank = 99
    screen_shared = False
    for w in windows:
        exe = str(w.get("exe") or "").lower().removesuffix(".exe")
        title = str(w.get("title") or "").strip()
        pid = int(w.get("pid") or 0)
        hwnd = int(w.get("hwnd") or 0)
        if not title or exe in ("obs64", "obs32", "kdenlive", "vlc", "mpv"):
            continue
        if _SHARE_RX.search(title):
            screen_shared = True
        is_browser = exe in _BROWSER_EXES
        if is_browser and _MEDIA_TITLE_EXCLUDE_RE.search(title):
            continue
        cand = None
        crank = 99
        pcand = None
        prank = 99
        if exe in ("zoom", "zoom.us") and re.search(r"zoom\s*(?:meeting|toplant|webinar)|meeting\s*controls", title, re.I):
            cand = {"meetingWindow": True, "meetingApp": "Zoom", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            crank = 1
        elif is_browser and re.search(r"zoom\s*(?:meeting|toplant|webinar)|zoom\.us/(?:j|w)/", title, re.I):
            cand = {"meetingWindow": True, "meetingApp": "Zoom", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            crank = 1
        elif re.search(r"\bmeet\s*[-–—]\s*[a-z]{3}-[a-z]{4}-[a-z]{3}\b|meet\.google\.com", title, re.I):
            cand = {"meetingWindow": True, "meetingApp": "Google Meet", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            crank = 1
        elif (exe in ("ms-teams", "teams") or re.search(r"microsoft\s*teams|teams\.microsoft\.com", title, re.I)) and re.search(
            r"\b(meeting|toplant[ıi]|calling|g[oö]r[uü][sş]me|huddle|screen shar)\b", title, re.I
        ):
            cand = {"meetingWindow": True, "meetingApp": "Microsoft Teams", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            crank = 1
        elif re.search(r"jitsi\s*meet|meet\.jit\.si", title, re.I):
            cand = {"meetingWindow": True, "meetingApp": "Jitsi Meet", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            crank = 2
        elif is_browser and re.search(r"\bgoogle\s*meet\b", title, re.I):
            pcand = {"meetingWindow": False, "meetingApp": "Google Meet", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            prank = 1
        elif is_browser and re.search(r"\bcanl[ıi]\s*(?:ders|toplant[ıi])\b", title, re.I):
            pcand = {"meetingWindow": False, "meetingApp": "Toplantı", "meetingTitle": title[:64], "meetingPid": pid, "meetingParticipants": 0}
            prank = 2
        elif active_hwnd and hwnd == active_hwnd and (exe == "whatsapp" or re.search(r"\bwhatsapp\b", title, re.I)):
            pcand = {"meetingWindow": False, "meetingApp": "WhatsApp", "meetingTitle": "", "meetingPid": pid, "meetingParticipants": 0}
            prank = 2

        if cand and crank < found_rank:
            found, found_rank = cand, crank
        if pcand and prank < passive_rank:
            passive, passive_rank = pcand, prank

    out = found or passive or {"meetingWindow": False, "meetingApp": "", "meetingTitle": "", "meetingPid": 0, "meetingParticipants": 0}
    out["meetingScreen"] = screen_shared
    return out


class _MONITORINFO(ctypes.Structure):
    _fields_ = [
        ("cbSize", wintypes.DWORD),
        ("rcMonitor", wintypes.RECT),
        ("rcWork", wintypes.RECT),
        ("dwFlags", wintypes.DWORD),
    ]


class WinContextTracker:
    def __init__(self) -> None:
        self._own_pid = os.getpid()

    def _exe_for_pid(self, pid: int) -> tuple[str, str]:
        if not IS_WINDOWS or pid <= 0:
            return ("", "")
        try:
            k32 = ctypes.windll.kernel32
            h = k32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
            if not h:
                return ("", "")
            try:
                buf = ctypes.create_unicode_buffer(1024)
                sz = wintypes.DWORD(1024)
                if k32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(sz)):
                    p = Path(buf.value)
                    return (p.stem.lower(), str(p))
            finally:
                k32.CloseHandle(h)
        except Exception:
            pass
        return ("", "")

    def enumerate_windows(self) -> list[dict[str, object]]:
        if not IS_WINDOWS:
            return []
        user32 = ctypes.windll.user32
        fg = int(user32.GetForegroundWindow() or 0)
        out: list[dict[str, object]] = []
        WNDENUMPROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

        def cb(hwnd, _lp):
            try:
                if not user32.IsWindowVisible(hwnd) or user32.IsIconic(hwnd):
                    return True
                length = user32.GetWindowTextLengthW(hwnd)
                if length <= 0:
                    return True
                buf = ctypes.create_unicode_buffer(min(512, length + 1))
                user32.GetWindowTextW(hwnd, buf, len(buf))
                title = buf.value.strip()
                if not title or title.startswith("Efon Dynamic Island"):
                    return True
                pid = wintypes.DWORD(0)
                user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
                if int(pid.value) == self._own_pid:
                    return True
                exe, full_path = self._exe_for_pid(int(pid.value))
                out.append({
                    "hwnd": int(hwnd),
                    "pid": int(pid.value),
                    "exe": exe,
                    "path": full_path,
                    "title": title,
                    "active": int(hwnd) == fg,
                })
            except Exception:
                pass
            return True

        user32.EnumWindows(WNDENUMPROC(cb), 0)
        return out

    def snapshot(self) -> dict[str, object]:
        empty = {
            "version": 4,
            "fullscreen": False,
            "game": False,
            "screenName": "DISPLAY1",
            "x": 0,
            "y": 0,
            "width": 1920,
            "height": 1080,
            "pid": 0,
            "resourceClass": "",
            "desktopEntry": "",
            "appWindowCount": 0,
            "meetingWindow": False,
            "meetingApp": "",
            "meetingTitle": "",
            "meetingPid": 0,
            "meetingParticipants": 0,
            "meetingScreen": False,
            "cursorSupported": True,
            "cursorIdle": False,
        }
        if not IS_WINDOWS:
            return empty
        try:
            user32 = ctypes.windll.user32
            fg = int(user32.GetForegroundWindow() or 0)
            wins = self.enumerate_windows()
            mt = classify_windows_meeting(wins, fg)
            if not fg:
                empty.update(mt)
                return empty
            pid = wintypes.DWORD(0)
            user32.GetWindowThreadProcessId(wintypes.HWND(fg), ctypes.byref(pid))
            exe, full_path = self._exe_for_pid(int(pid.value))
            if int(pid.value) == self._own_pid:
                empty.update(mt)
                return empty
            rect = wintypes.RECT()
            user32.GetWindowRect(wintypes.HWND(fg), ctypes.byref(rect))
            hmon = user32.MonitorFromWindow(wintypes.HWND(fg), 2)
            mi = _MONITORINFO()
            mi.cbSize = ctypes.sizeof(mi)
            mx, my, mw, mh = 0, 0, 1920, 1080
            if user32.GetMonitorInfoW(hmon, ctypes.byref(mi)):
                mx, my = int(mi.rcMonitor.left), int(mi.rcMonitor.top)
                mw = max(1, int(mi.rcMonitor.right - mi.rcMonitor.left))
                mh = max(1, int(mi.rcMonitor.bottom - mi.rcMonitor.top))
            w_w = int(rect.right - rect.left)
            w_h = int(rect.bottom - rect.top)
            covers = (w_w >= mw - 2) and (w_h >= mh - 2) and (rect.left <= mx + 2) and (rect.top <= my + 2)
            is_game = bool(_GAME_EXES_RE.match(exe) or (covers and exe and exe not in _NON_GAME_EXES))
            win_count = sum(1 for item in wins if item.get("exe") == exe) if exe else 0
            empty.update({
                "fullscreen": bool(covers),
                "game": bool(covers and is_game),
                "x": mx,
                "y": my,
                "width": mw,
                "height": mh,
                "pid": int(pid.value),
                "resourceClass": exe,
                "desktopEntry": exe,
                "appWindowCount": min(2, win_count),
            })
            empty.update(mt)
        except Exception:
            pass
        return empty
