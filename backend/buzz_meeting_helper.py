#!/usr/bin/env python3
"""Headless Buzz live meeting speech-to-text worker (no GUI window; streams live notes to disk and auto-saves)."""
from __future__ import annotations

import argparse
import contextlib
import datetime
import gc
import json
import logging
import os
import re
import signal
import sys
import tempfile
import time
from pathlib import Path
from typing import Optional

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

# Preload Buzz CUDA libraries and HuggingFace cache location before importing torch/Qt.
import buzz.cuda_setup  # noqa: F401
from platformdirs import user_cache_dir, user_log_dir

_model_root = os.environ.get("BUZZ_MODEL_ROOT")
if _model_root:
    os.environ.setdefault("HF_HOME", os.path.dirname(_model_root))
else:
    os.environ.setdefault("HF_HOME", user_cache_dir("Buzz"))
os.environ.setdefault("BUZZ_DISABLE_TELEMETRY", "1")

import sounddevice
from PyQt6.QtCore import QCoreApplication, QObject, QThread, QThreadPool, QTimer

from buzz.__version__ import VERSION
from buzz.assets import APP_BASE_DIR
from buzz.model_loader import ModelDownloader, ModelType, TranscriptionModel
from buzz.settings.recording_transcriber_mode import RecordingTranscriberMode
from buzz.settings.settings import APP_NAME, Settings
from buzz.store.keyring_store import Key, get_password
from buzz.transcriber.recording_transcriber import RecordingTranscriber
from buzz.transcriber.transcriber import Task, TranscriptionOptions

os.environ["PATH"] = os.environ.get("PATH", "") + os.pathsep + APP_BASE_DIR

REAL_CHARS_RE = re.compile(r"\w")
NO_SPACE_SENTENCE_RE = re.compile(r"([.!?。！？])([A-Z])")


def _sanitize_filename(name: str, fallback: str = "Toplantı") -> str:
    clean = re.sub(r'[\\/:*?"<>|\r\n\t\x00-\x1f\x7f]+', " ", str(name or ""))
    clean = re.sub(r"\s+", " ", clean).strip(" .")
    return (clean[:64].strip(" .")) or fallback


def _unique_note_path(out_dir: Path, meeting_name: str, started_ms: int) -> Path:
    out_dir.mkdir(parents=True, exist_ok=True)
    dt = datetime.datetime.fromtimestamp(started_ms / 1000.0 if started_ms > 0 else time.time())
    stamp = dt.strftime("%Y-%m-%d %H-%M")
    safe = _sanitize_filename(meeting_name)
    candidate = out_dir / f"{safe} - {stamp}.txt"
    idx = 2
    while candidate.exists():
        candidate = out_dir / f"{safe} - {stamp} ({idx}).txt"
        idx += 1
    return candidate


def _atomic_write(path: Path, data: bytes, prefix: str = ".buzz-tmp-") -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=prefix, dir=path.parent)
    try:
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
        os.replace(tmp, path)
    finally:
        Path(tmp).unlink(missing_ok=True)


def _atomic_write_json(path: Path, payload: dict) -> None:
    _atomic_write(path, json.dumps(payload, ensure_ascii=False).encode("utf-8"), prefix=".buzz-state-")


def _atomic_write_text(path: Path, text: str) -> None:
    _atomic_write(path, text.encode("utf-8"), prefix=".buzz-note-")


def _find_common_part(text1: str, text2: str) -> str:
    n, m = len(text1), len(text2)
    max_len = 0
    end_idx = 0
    prev = [0] * (m + 1)
    for i in range(1, n + 1):
        curr = [0] * (m + 1)
        c1 = text1[i - 1]
        for j in range(1, m + 1):
            if c1 == text2[j - 1]:
                val = prev[j - 1] + 1
                curr[j] = val
                if val > max_len:
                    max_len = val
                    end_idx = i
        prev = curr
    common = text1[end_idx - max_len : end_idx]
    return common if len(common) >= 5 else ""


def _merge_no_overlap(text1: str, text2: str) -> str:
    overlap = 0
    for i in range(1, min(len(text1), len(text2)) + 1):
        if text1[-i:] == text2[:i]:
            overlap = i
    return text1 + text2[overlap:]


def _select_pulse_input_device() -> Optional[int]:
    try:
        devices = sounddevice.query_devices()
        for idx, dev in enumerate(devices):
            if isinstance(dev, dict) and str(dev.get("name", "")).strip().lower() == "pulse" and int(dev.get("max_input_channels") or 0) > 0:
                return int(dev.get("index", idx))
        default_in = sounddevice.default.device[0]
        if default_in is not None and int(default_in) >= 0:
            return int(default_in)
        for idx, dev in enumerate(devices):
            if isinstance(dev, dict) and int(dev.get("max_input_channels") or 0) > 0:
                return int(dev.get("index", idx))
    except Exception:
        logging.exception("Failed querying sounddevice inputs")
    return None


def _configure_cuda_memory_env(options: TranscriptionOptions) -> str:
    """Enable reduced GPU VRAM (int8_float16) on <=9.5 GiB GPUs or fall back to CPU if free VRAM is critically low."""
    if os.environ.get("BUZZ_FORCE_CPU", "false").lower() == "true":
        return "cpu"
    try:
        import torch
        if not torch.cuda.is_available():
            return "cpu"
        free_b, total_b = torch.cuda.mem_get_info()
    except Exception:
        return "auto"
    free_mb = free_b / 1048576.0
    total_mb = total_b / 1048576.0
    if free_mb < 1400.0:
        os.environ["BUZZ_FORCE_CPU"] = "true"
        os.environ["CUDA_VISIBLE_DEVICES"] = ""
        logging.warning("CUDA free VRAM too low (%.0f/%.0f MiB); switching to CPU", free_mb, total_mb)
        return "cpu"
    model_name = str(getattr(getattr(options, "model", None), "whisper_model_size", "") or "").lower()
    is_heavy = any(k in model_name for k in ("large", "medium", "turbo"))
    if (is_heavy or total_mb <= 9600.0 or free_mb < 5200.0) and os.environ.get("BUZZ_REDUCE_GPU_MEMORY", "false").lower() != "true":
        os.environ["BUZZ_REDUCE_GPU_MEMORY"] = "true"
        logging.info("Auto-enabled BUZZ_REDUCE_GPU_MEMORY=true (free=%.0f MiB total=%.0f MiB)", free_mb, total_mb)
        return "reduce_gpu"
    return "gpu"


def _is_cuda_oom_message(err: str) -> bool:
    low = str(err or "").lower()
    has_mem = any(tok in low for tok in ("out of memory", "oom", "alloc", "memory"))
    has_gpu = any(tok in low for tok in ("cuda", "cublas", "cudnn"))
    return ("out of memory" in low) or (has_mem and has_gpu)


class HeadlessBuzzRecorder(QObject):
    def __init__(
        self,
        state_path: Path,
        stop_flag: Path,
        meta_path: Path,
        live_path: Path,
        initial_name: str,
        app_label: str,
        out_dir: Path,
        started_ms: int,
        session_key: str,
        defer_save: bool = False,
    ) -> None:
        super().__init__()
        self.state_path = state_path
        self.stop_flag = stop_flag
        self.meta_path = meta_path
        self.live_path = live_path
        self.meeting_name = str(initial_name or app_label or "Toplantı").strip()
        self.app_label = str(app_label or "Toplantı").strip()
        self.out_dir = out_dir
        self.started_ms = int(started_ms or round(time.time() * 1000))
        self.session_key = session_key
        self.defer_save = bool(defer_save)

        self.settings = Settings()
        self.transcriber_mode = list(RecordingTranscriberMode)[
            int(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_MODE, default_value=0) or 0)
        ]
        self.options = self._build_options()
        self.device_id = _select_pulse_input_device()
        self.sample_rate = (
            RecordingTranscriber.get_device_sample_rate(self.device_id)
            if self.device_id is not None
            else RecordingTranscriber.SAMPLE_RATE
        )

        self.transcriber: Optional[RecordingTranscriber] = None
        self.transcription_thread: Optional[QThread] = None
        self.model_loader: Optional[ModelDownloader] = None
        self.lines: list[str] = []
        self.body_text = ""
        self._stop_handled = False
        self._final_saved = False
        self._saved_path = ""
        self._staged_path = ""
        self._error_message = ""
        self._warning_message = ""
        self._peak_window_amp = 0.0
        self._last_max_amp = 0.0
        self._last_heartbeat_ts = time.monotonic()
        self._recording_started_ts = 0.0
        self._inprocess_oom_attempts = 0
        self._live_draft_path = self.state_path.with_suffix(".draft.txt")

        self._poll_timer = QTimer(self)
        self._poll_timer.setInterval(400)
        self._poll_timer.timeout.connect(self._poll_control_files)
        self._poll_timer.start()

        self._force_exit_timer = QTimer(self)
        self._force_exit_timer.setSingleShot(True)
        self._force_exit_timer.timeout.connect(self._finalize_and_quit)

        QTimer.singleShot(50, self._start_recording)

    def _build_options(self) -> TranscriptionOptions:
        model_types = [m for m in ModelType if m.is_available()]
        default_model = TranscriptionModel(model_type=model_types[0]) if model_types else None
        selected = self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_MODEL, default_value=default_model)
        if selected is None or (model_types and selected.model_type not in model_types):
            selected = default_model
        lang = str(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_LANGUAGE, default_value="") or "")
        silence_th = float(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_SILENCE_THRESHOLD, default_value=0.0025))
        if os.environ.get("PULSE_SOURCE", "") == "efon_buzz_mix.monitor" and silence_th > 0.004:
            logging.info("Clamping headless mix silence_threshold %.4f -> 0.0040", silence_th)
            silence_th = 0.004
        return TranscriptionOptions(
            model=selected,
            task=self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_TASK, default_value=Task.TRANSCRIBE),
            language=lang if lang else None,
            openai_access_token=get_password(key=Key.OPENAI_API_KEY),
            initial_prompt=str(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_INITIAL_PROMPT, default_value="") or ""),
            word_level_timings=False,
            enable_llm_translation=bool(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_ENABLE_LLM_TRANSLATION, default_value=False)),
            llm_model=str(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_LLM_MODEL, default_value="") or ""),
            llm_prompt=str(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_LLM_PROMPT, default_value="") or ""),
            silence_threshold=silence_th,
            line_separator=str(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_LINE_SEPARATOR, default_value="\n\n") or "\n\n"),
            transcription_step=float(self.settings.value(key=Settings.Key.RECORDING_TRANSCRIBER_TRANSCRIPTION_STEP, default_value=3.5)),
        )

    def _on_amplitude(self, amp: float) -> None:
        try:
            val = float(amp or 0.0)
        except (TypeError, ValueError):
            return
        if val > self._peak_window_amp:
            self._peak_window_amp = val
        if val > self._last_max_amp:
            self._last_max_amp = val
        if val > 0.0001 and self._warning_message:
            self._warning_message = ""
            self._write_state("stopping" if self._stop_handled else "recording")

    def _write_state(self, status: str) -> None:
        existing = {}
        with contextlib.suppress(Exception):
            if self.state_path.is_file():
                existing = json.loads(self.state_path.read_text(encoding="utf-8"))
        if not isinstance(existing, dict):
            existing = {}
        body = self.body_text.strip()
        nonempty_lines = [ln.strip() for ln in body.splitlines() if ln.strip()]
        existing.update({
            "innerPid": os.getpid(),
            "headless": True,
            "status": status,
            "sessionKey": self.session_key,
            "meetingName": self.meeting_name,
            "app": self.app_label,
            "startedAtMs": self.started_ms,
            "outputDir": str(self.out_dir),
            "savedPath": self._saved_path,
            "stagedPath": getattr(self, "_staged_path", ""),
            "charCount": len(body),
            "lineCount": len(nonempty_lines),
            "lastLine": nonempty_lines[-1][:140] if nonempty_lines else "",
            "error": self._error_message,
            "warning": self._warning_message,
            "maxAmplitude": round(self._last_max_amp, 5),
            "updatedAt": round(time.time(), 3),
        })
        try:
            _atomic_write_json(self.state_path, existing)
        except OSError:
            logging.exception("Buzz state could not be written")

    def _start_recording(self) -> None:
        if self._stop_handled:
            return
        if self.device_id is None or self.device_id == -1:
            self._on_error("Ses giriş aygıtı bulunamadı.")
            return
        _configure_cuda_memory_env(self.options)
        model_path = self.options.model.get_local_model_path() if self.options.model else None
        if model_path is not None:
            self._on_model_loaded(model_path)
            return
        if self.options.model is None:
            self._on_error("Buzz konuşma modeli bulunamadı.")
            return
        self._write_state("starting")
        self.model_loader = ModelDownloader(model=self.options.model)
        self.model_loader.signals.error.connect(self._on_error)
        self.model_loader.signals.finished.connect(self._on_model_loaded)
        QThreadPool.globalInstance().start(self.model_loader)

    def _on_model_loaded(self, model_path: str) -> None:
        self.model_loader = None
        if self._stop_handled:
            self._finalize_and_quit()
            return
        if model_path == "" and self.options.model.model_type != ModelType.OPEN_AI_WHISPER_API:
            self._on_error("Buzz model yolu boş.")
            return

        self.transcription_thread = QThread()
        self.transcriber = RecordingTranscriber(
            input_device_index=self.device_id,
            sample_rate=self.sample_rate,
            transcription_options=self.options,
            model_path=model_path,
            sounddevice=sounddevice,
        )
        self.transcriber.moveToThread(self.transcription_thread)
        self.transcription_thread.started.connect(self.transcriber.start)
        self.transcription_thread.finished.connect(self.transcription_thread.deleteLater)
        self.transcription_thread.finished.connect(self._on_thread_finished)
        self.transcriber.transcription.connect(self._on_next_transcription)
        self.transcriber.amplitude_changed.connect(self._on_amplitude)
        self.transcriber.average_amplitude_changed.connect(self._on_amplitude)
        self.transcriber.finished.connect(self._on_transcriber_finished)
        self.transcriber.error.connect(self._on_error)
        self._recording_started_ts = time.monotonic()
        self._last_heartbeat_ts = self._recording_started_ts
        self.transcription_thread.start()
        self._write_state("recording")

    def _on_thread_finished(self) -> None:
        self.transcription_thread = None

    def _on_next_transcription(self, raw_text: str) -> None:
        text = str(raw_text or "").strip()
        if not text or not REAL_CHARS_RE.search(text):
            return
        if self.transcriber_mode == RecordingTranscriberMode.APPEND_BELOW:
            self.lines.append(text)
            self.body_text = self.options.line_separator.join(self.lines)
        elif self.transcriber_mode == RecordingTranscriberMode.APPEND_ABOVE:
            self.lines.insert(0, text)
            self.body_text = self.options.line_separator.join(self.lines)
        else:
            self.lines.append(text)
            merged = " ".join(self.lines[-10:])
            common = _find_common_part(self.body_text, merged)
            if common:
                idx = self.body_text.rfind(common)
                m_idx = merged.find(common)
                self.body_text = self.body_text[:idx] + merged[m_idx:]
            else:
                self.body_text = _merge_no_overlap(self.body_text, text).strip()
            self.body_text = NO_SPACE_SENTENCE_RE.sub(r"\1 \2", self.body_text)

        clean_body = self.body_text.strip()
        if clean_body:
            try:
                _atomic_write_text(self.live_path, clean_body + "\n")
                _atomic_write_text(self._live_draft_path, self._format_note_document(clean_body))
            except OSError:
                logging.exception("Buzz live draft could not be written")
        self._write_state("stopping" if self._stop_handled else "recording")

    def _sync_metadata(self) -> None:
        try:
            if not self.meta_path.is_file():
                return
            meta = json.loads(self.meta_path.read_text(encoding="utf-8"))
            if not isinstance(meta, dict):
                return
            new_app = str(meta.get("app") or "").strip()
            new_name = str(meta.get("meetingName") or "").strip()
            new_dir = str(meta.get("outputDir") or "").strip()
            changed = False
            if new_app and new_app != self.app_label:
                self.app_label = new_app
                changed = True
            if new_name and new_name != self.meeting_name:
                if self.meeting_name in ("", "Toplantı", "Canlı Ders", "Google Chrome", "Chrome") or new_name not in ("Toplantı", "Canlı Ders"):
                    self.meeting_name = new_name
                    changed = True
            if new_dir:
                p = Path(new_dir).expanduser()
                if p != self.out_dir:
                    self.out_dir = p
                    changed = True
            if changed:
                self._write_state("stopping" if self._stop_handled else "recording")
        except Exception:
            pass

    def _poll_control_files(self) -> None:
        self._sync_metadata()
        if not self._stop_handled and self.stop_flag.exists():
            self.request_stop()
            return
        now = time.monotonic()
        if self.transcriber is not None and not self._stop_handled and (now - self._last_heartbeat_ts) >= 10.0:
            self._last_heartbeat_ts = now
            self._last_max_amp = round(self._peak_window_amp, 5)
            self._peak_window_amp = 0.0
            if (
                self._recording_started_ts > 0
                and (now - self._recording_started_ts) >= 25.0
                and not self.lines
                and self._last_max_amp <= 0.00001
            ):
                self._warning_message = "Ses karışımı şu an ses almıyor."
            self._write_state("recording")

    def request_stop(self) -> None:
        if self._stop_handled:
            return
        self._stop_handled = True
        self._poll_timer.stop()
        self._sync_metadata()
        self._write_state("stopping")
        self._force_exit_timer.start(12000)
        if self.model_loader is not None:
            with contextlib.suppress(Exception):
                self.model_loader.cancel()
        if self.transcriber is not None:
            self.transcriber.stop_recording()
        else:
            QTimer.singleShot(50, self._finalize_and_quit)

    def _on_transcriber_finished(self) -> None:
        if self.transcription_thread is not None:
            self.transcription_thread.quit()
        if self.transcriber is not None:
            self.transcriber.deleteLater()
            self.transcriber = None
        QTimer.singleShot(80, self._finalize_and_quit)

    def _format_note_document(self, body: str) -> str:
        start_dt = datetime.datetime.fromtimestamp(self.started_ms / 1000.0 if self.started_ms > 0 else time.time())
        end_dt = datetime.datetime.now()
        return "\n".join([
            f"Toplantı: {self.meeting_name or self.app_label or 'Toplantı'}",
            f"Uygulama: {self.app_label or 'Toplantı'}",
            f"Başlangıç: {start_dt.strftime('%Y-%m-%d %H:%M')}",
            f"Bitiş: {end_dt.strftime('%Y-%m-%d %H:%M')}",
            "",
            body.strip(),
            "",
        ])

    def _save_final_note(self, final_status: str = "stopped") -> None:
        if self._final_saved:
            return
        self._final_saved = True
        self._sync_metadata()
        body = self.body_text.strip()
        live_path = getattr(self, "live_path", None)
        if body:
            try:
                if getattr(self, "defer_save", False):
                    target = self.state_path.with_suffix(".staged.txt")
                    _atomic_write_text(target, self._format_note_document(body))
                    self._staged_path = str(target)
                    self._saved_path = ""
                else:
                    target = _unique_note_path(self.out_dir, self.meeting_name or self.app_label, self.started_ms)
                    _atomic_write_text(target, self._format_note_document(body))
                    self._saved_path = str(target)
                with contextlib.suppress(OSError):
                    self._live_draft_path.unlink(missing_ok=True)
                    if live_path is not None:
                        live_path.unlink(missing_ok=True)
            except Exception as exc:
                self._error_message = f"Not kaydedilemedi: {exc}"
                logging.exception("Failed saving meeting note")
        else:
            with contextlib.suppress(OSError):
                self._live_draft_path.unlink(missing_ok=True)
                if live_path is not None:
                    live_path.unlink(missing_ok=True)
        self._write_state(final_status)

    def _finalize_and_quit(self) -> None:
        self._force_exit_timer.stop()
        self._save_final_note("stopped")
        with contextlib.suppress(OSError):
            if getattr(self, "stop_flag", None) is not None:
                self.stop_flag.unlink(missing_ok=True)
        if self.transcription_thread is not None and self.transcription_thread.isRunning():
            self.transcription_thread.quit()
            self.transcription_thread.wait(2000)
        QCoreApplication.quit()

    def _teardown_failed_transcriber(self) -> None:
        if self.transcriber is not None:
            with contextlib.suppress(Exception):
                self.transcriber.stop_recording()
            self.transcriber.deleteLater()
            self.transcriber = None
        if self.transcription_thread is not None:
            with contextlib.suppress(Exception):
                self.transcription_thread.quit()
                self.transcription_thread.wait(2500)
            self.transcription_thread.deleteLater()
            self.transcription_thread = None
        gc.collect()
        with contextlib.suppress(Exception):
            import torch
            if torch.cuda.is_available():
                torch.cuda.empty_cache()

    def _on_error(self, error: str) -> None:
        err_text = str(error or "Buzz kayıt hatası")
        logging.error("HeadlessBuzzRecorder error: %s", err_text)
        is_oom = _is_cuda_oom_message(err_text)
        if is_oom and not self._stop_handled and self._inprocess_oom_attempts < 2 and os.environ.get("BUZZ_FORCE_CPU", "false").lower() != "true":
            self._inprocess_oom_attempts += 1
            if os.environ.get("BUZZ_REDUCE_GPU_MEMORY", "false").lower() != "true":
                os.environ["BUZZ_REDUCE_GPU_MEMORY"] = "true"
                fb_mode = "reduce_gpu"
            else:
                os.environ["BUZZ_FORCE_CPU"] = "true"
                os.environ["CUDA_VISIBLE_DEVICES"] = ""
                fb_mode = "cpu"
            with contextlib.suppress(OSError):
                _atomic_write_json(
                    self.state_path.with_name("buzz-cuda-fallback.json"),
                    {"ts": round(time.time(), 3), "reason": "cuda_oom", "mode": fb_mode},
                )
            logging.warning("Recovering in-process from CUDA/OOM via mode=%s (attempt=%d)", fb_mode, self._inprocess_oom_attempts)
            self._error_message = ""
            self._teardown_failed_transcriber()
            self._write_state("starting")
            QTimer.singleShot(300, self._start_recording)
            return

        self._error_message = err_text
        if is_oom:
            with contextlib.suppress(OSError):
                _atomic_write_json(
                    self.state_path.with_name("buzz-cuda-fallback.json"),
                    {"ts": round(time.time(), 3), "reason": "cuda_oom", "mode": "cpu"},
                )
        if self.transcription_thread is not None:
            self.transcription_thread.quit()
        self._save_final_note("error")
        QCoreApplication.quit()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--state", required=True)
    parser.add_argument("--stop-flag", required=True)
    parser.add_argument("--meta-file", required=True)
    parser.add_argument("--live-file", required=True)
    parser.add_argument("--name", default="Toplantı")
    parser.add_argument("--app", default="Toplantı")
    parser.add_argument("--out-dir", required=True)
    parser.add_argument("--started-ms", type=int, default=0)
    parser.add_argument("--session-key", default="")
    parser.add_argument("--defer-save", action="store_true")
    args = parser.parse_args()

    log_dir = user_log_dir(appname="Buzz")
    os.makedirs(log_dir, exist_ok=True)
    logging.basicConfig(
        level=logging.INFO,
        format="[%(asctime)s] %(levelname)s %(module)s.%(funcName)s:%(lineno)d -> %(message)s",
        handlers=[
            logging.FileHandler(os.path.join(log_dir, "logs.txt"), encoding="utf-8"),
            logging.StreamHandler(sys.stderr),
        ],
        force=True,
    )

    app = QCoreApplication(sys.argv[:1])
    app.setApplicationName(APP_NAME)
    app.setApplicationVersion(VERSION)
    settings = Settings()
    if settings.value(key=Settings.Key.FORCE_CPU, default_value=False):
        os.environ["BUZZ_FORCE_CPU"] = "true"
    if settings.value(key=Settings.Key.REDUCE_GPU_MEMORY, default_value=False):
        os.environ["BUZZ_REDUCE_GPU_MEMORY"] = "true"

    recorder = HeadlessBuzzRecorder(
        state_path=Path(args.state),
        stop_flag=Path(args.stop_flag),
        meta_path=Path(args.meta_file),
        live_path=Path(args.live_file),
        initial_name=args.name,
        app_label=args.app,
        out_dir=Path(args.out_dir).expanduser(),
        started_ms=args.started_ms,
        session_key=args.session_key,
        defer_save=args.defer_save,
    )

    def _sig_stop(*_a):
        QTimer.singleShot(0, recorder.request_stop)

    signal.signal(signal.SIGTERM, _sig_stop)
    signal.signal(signal.SIGINT, _sig_stop)
    signal.signal(signal.SIGUSR1, _sig_stop)

    sig_pump = QTimer()
    sig_pump.setInterval(250)
    sig_pump.timeout.connect(lambda: None)
    sig_pump.start()

    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
