# SPDX-License-Identifier: GPL-3.0-or-later
"""Windows GlobalSystemMediaTransportControls (SMTC) media reader & transport controller."""
from __future__ import annotations
import ctypes
import json
import subprocess
import time

from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, cache_dir, resolve_bin

_VK_MEDIA_NEXT_TRACK = 0xB0
_VK_MEDIA_PREV_TRACK = 0xB1
_VK_MEDIA_STOP = 0xB2
_VK_MEDIA_PLAY_PAUSE = 0xB3
_KEYEVENTF_KEYUP = 0x0002

_SMTC_PS = r"""
$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Runtime.WindowsRuntime | Out-Null
$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType=WindowsRuntime]
$null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType=WindowsRuntime]
function Await($asyncOp, $resultType) {
    $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.IsGenericMethod })[0].MakeGenericMethod($resultType)
    $t = $asTask.Invoke($null, @($asyncOp))
    $t.Wait(1500) | Out-Null
    if ($t.IsCompletedSuccessfully) { return $t.Result }
    return $null
}
$mgr = Await ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
if (-not $mgr) { Write-Output '{"available":false}'; exit 0 }
$ses = $mgr.GetCurrentSession()
if (-not $ses) {
    $all = $mgr.GetSessions()
    if ($all -and $all.Count -gt 0) { $ses = $all[0] }
}
if (-not $ses) { Write-Output '{"available":false}'; exit 0 }
$pb = $ses.GetPlaybackInfo()
$tl = $ses.GetTimelineProperties()
$mp = Await ($ses.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
$thumbOut = '__THUMB_PATH__'
$artUrl = ''
if ($mp -and $mp.Thumbnail) {
    try {
        $st = Await ($mp.Thumbnail.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
        if ($st -and $st.Size -gt 0 -and $st.Size -lt 5242880) {
            $reader = [Windows.Storage.Streams.DataReader]::new($st.GetInputStreamAt(0))
            $bytes = New-Object byte[] $st.Size
            $null = Await ($reader.LoadAsync($st.Size)) ([uint32])
            $reader.ReadBytes($bytes)
            [System.IO.File]::WriteAllBytes($thumbOut, $bytes)
            $artUrl = 'file:///' + ($thumbOut -replace '\\','/')
        }
    } catch {}
}
$status = if ($pb) { [string]$pb.PlaybackStatus } else { '' }
$obj = @{
    available = $true
    appId = [string]$ses.SourceAppUserModelId
    playing = ($status -eq 'Playing')
    paused = ($status -eq 'Paused')
    title = if ($mp) { [string]$mp.Title } else { '' }
    artist = if ($mp) { [string]$mp.Artist } else { '' }
    album = if ($mp) { [string]$mp.AlbumTitle } else { '' }
    artUrl = $artUrl
    positionSec = if ($tl) { [double]$tl.Position.TotalSeconds } else { 0.0 }
    durationSec = if ($tl) { [double]$tl.EndTime.TotalSeconds } else { 0.0 }
}
$obj | ConvertTo-Json -Compress
"""


class WinMediaBackend:
    def __init__(self) -> None:
        self._thumb_path = cache_dir() / "smtc_cover.png"
        self._last: dict[str, object] = {
            "available": False,
            "playing": False,
            "paused": False,
            "title": "",
            "artist": "",
            "album": "",
            "appId": "",
            "artUrl": "",
            "positionSec": 0.0,
            "durationSec": 0.0,
        }
        self._last_ts = 0.0

    def query_smtc(self) -> dict[str, object]:
        if not IS_WINDOWS:
            return dict(self._last)
        now = time.monotonic()
        if now - self._last_ts < 0.7:
            return dict(self._last)
        self._last_ts = now
        script = _SMTC_PS.replace("__THUMB_PATH__", str(self._thumb_path).replace("'", "''"))
        try:
            res = subprocess.run(
                [resolve_bin("powershell"), "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", script],
                capture_output=True, text=True, timeout=2.5, creationflags=CREATE_NO_WINDOW
            )
            if res.returncode == 0 and res.stdout.strip().startswith("{"):
                data = json.loads(res.stdout.strip().splitlines()[-1])
                if isinstance(data, dict):
                    self._last = {
                        "available": bool(data.get("available")),
                        "playing": bool(data.get("playing")),
                        "paused": bool(data.get("paused")),
                        "title": str(data.get("title") or ""),
                        "artist": str(data.get("artist") or ""),
                        "album": str(data.get("album") or ""),
                        "appId": str(data.get("appId") or ""),
                        "artUrl": str(data.get("artUrl") or ""),
                        "positionSec": float(data.get("positionSec") or 0.0),
                        "durationSec": float(data.get("durationSec") or 0.0),
                    }
        except Exception:
            pass
        return dict(self._last)

    def _send_vk(self, vk: int) -> bool:
        if not IS_WINDOWS:
            return True
        try:
            u32 = ctypes.windll.user32
            u32.keybd_event(vk, 0, 0, 0)
            u32.keybd_event(vk, 0, _KEYEVENTF_KEYUP, 0)
            self._last_ts = 0.0
            return True
        except Exception:
            return False

    def play_pause(self) -> bool:
        return self._send_vk(_VK_MEDIA_PLAY_PAUSE)

    def next_track(self) -> bool:
        return self._send_vk(_VK_MEDIA_NEXT_TRACK)

    def prev_track(self) -> bool:
        return self._send_vk(_VK_MEDIA_PREV_TRACK)

    def stop(self) -> bool:
        return self._send_vk(_VK_MEDIA_STOP)
