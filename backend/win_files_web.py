# SPDX-License-Identifier: GPL-3.0-or-later
"""Safe workspace file tools, web search/fetch, PowerShell exec, and TCP browser bridge for Windows."""
from __future__ import annotations

import contextlib
import difflib
import fnmatch
import hashlib
import html
import ipaddress
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import socket
import stat
import subprocess
import sys
import time
from typing import Any
import unicodedata
import urllib.parse
import urllib.request

from .win_paths import CREATE_NO_WINDOW, IS_WINDOWS, app_data_dir, cache_dir, resolve_bin

HOME = Path.home()
FILE_BACKUPS = app_data_dir() / "file-backups"
FILE_BACKUPS_KEPT = 100
FILE_READ_CHARS = 6000
FILE_READ_MAX = 2 * 1024 * 1024
FILE_EDIT_MAX = 1024 * 1024
FILE_NEW_TEXT_MAX = 20000
FILE_OLD_TEXT_MAX = 20000
FILE_DIFF_MAX = 16000

FILE_SECRET_NAMES = (
    "id_rsa*", "id_dsa*", "id_ecdsa*", "id_ed25519*", "*.pem", "*key*", "*.p12", "*.pfx",
    "*.jks", "*.kdbx", "*.kdb", "*.gpg", "*.asc", "*.age", "*.ovpn", "*wallet*", "*.env",
    "*.env.*", "*seed*", "*mnemonic*", "*recovery*", "*passphrase*", "pass", "pass.*",
    "*_pass.*", "*-pass.*", "*credential*", "*secret*", "*password*", "*passwd*", "*parola*",
    "*sifre*", "*token*", "*anahtar*", "*cuzdan*", "*kurtarma*", "known_hosts", "authorized_keys",
)
FILE_SKIP_DIRS = {"node_modules", "__pycache__", "venv", ".venv", ".git"}
FILE_BAD_CATEGORIES = frozenset({"Cc", "Cf", "Co", "Cn", "Cs", "Zl", "Zp"})
FILE_INVISIBLE = frozenset(
    {0x034F, 0x115F, 0x1160, 0x17B4, 0x17B5, 0x180B, 0x180C, 0x180D, 0x180E, 0x180F, 0x2800, 0x3164, 0xFFA0}
    | set(range(0xFE00, 0xFE10))
    | set(range(0xE0100, 0xE01F0))
)

_BLOCKED_EXEC_PATTERNS = (
    r"\bformat-volume\b|\bformat\s+[a-z]:|\bdiskpart\b|\bbcdedit\b|\bcipher\s+/w\b",
    r"\brm\s+-[a-z]*rf\s+[/~]|\bremove-item\b[^\n]*-[a-z]*recurse[^\n]*(?:\\windows|c:\\$)",
    r"\bdel\s+/[sqf]+\s+c:\\windows\b|\brd\s+/s\s+/q\s+c:\\windows\b",
    r"\breg\s+(?:delete|add)\s+hklm\\",
    r"(?:^|[\s/\\])(?:\.ssh[/\\]id_|\.gnupg[/\\]|token\.json|credentials\.json)",
    r"\b(?:curl|wget|iwr|invoke-webrequest)\b[^\n|]*\|\s*(?:iex|sh|bash|powershell)\b",
)

BROWSER_CTL_FILE = cache_dir() / "browser_ctl.json"
BROWSER_SCRIPT = Path(__file__).resolve().with_name("island_browser.py")


def file_bad_char(text: str, lines: bool = True) -> str | None:
    pos = 0
    while pos < len(text):
        ch = text[pos]
        if ch in ("\r", "\n"):
            if not lines:
                return f"satır sonu (U+{ord(ch):04X})"
            if ch == "\r":
                if pos + 1 >= len(text) or text[pos + 1] != "\n":
                    return "tek başına CR (U+000D)"
                pos += 1
        elif ch == "\t":
            if not lines:
                return "sekme karakteri (U+0009)"
        elif unicodedata.category(ch) in FILE_BAD_CATEGORIES or ord(ch) in FILE_INVISIBLE:
            return f"U+{ord(ch):04X}"
        pos += 1
    return None


def file_fold(name: str) -> str:
    def plain(text: str) -> str:
        return "".join(ch for ch in unicodedata.normalize("NFKD", text) if not unicodedata.combining(ch))

    return plain(plain(name).casefold()).replace("ı", "i")


def file_name_closed(name: str) -> bool:
    folded = file_fold(name)
    return name.startswith(".") or folded.startswith(".") or any(fnmatch.fnmatchcase(folded, pat) for pat in FILE_SECRET_NAMES)


def _is_reparse_or_link(path: Path) -> bool:
    try:
        st = os.lstat(path)
    except OSError:
        return False
    if stat.S_ISLNK(st.st_mode):
        return True
    attrs = getattr(st, "st_file_attributes", 0)
    return bool(attrs & 0x400)  # FILE_ATTRIBUTE_REPARSE_POINT on Windows


def _assert_safe_segments(target: Path, root: Path) -> None:
    if target == root:
        return
    try:
        rel = target.relative_to(root)
    except ValueError:
        raise ValueError("Bu yol izin verilen klasörlerin dışında.") from None
    cur = root
    for part in rel.parts:
        if file_name_closed(part):
            raise ValueError("Bu yol kapalı: gizli dosyalara ve parola, anahtar gibi dosyalara erişilemez.")
        bad = file_bad_char(part, lines=False)
        if bad:
            raise ValueError(f"Yolda görünmeyen veya yön değiştiren karakterler var ({bad}).")
        cur = cur / part
        if cur.exists() and _is_reparse_or_link(cur):
            raise ValueError("Güvenlik nedeniyle sembolik bağlantı veya reparse point açılamaz.")


def file_roots(raw: Any) -> list[str]:
    home_real = os.path.realpath(HOME)
    roots: list[str] = []
    for entry in raw if isinstance(raw, list) else []:
        if not isinstance(entry, str) or not entry.strip():
            continue
        expanded = os.path.expanduser(os.path.expandvars(entry.strip()))
        real = os.path.realpath(expanded)
        p_real = Path(real)
        p_home = Path(home_real)
        if not p_real.is_dir():
            continue
        try:
            rel = p_real.relative_to(p_home)
        except ValueError:
            continue
        if any(part.startswith(".") for part in rel.parts):
            continue
        if _is_reparse_or_link(p_real):
            continue
        if real not in roots:
            roots.append(real)
    if not roots:
        raise ValueError("Erişime açık klasör yok. Ada ayarlarındaki Asistan sayfasından klasör seçilebilir.")
    return roots


def file_path(raw: Any, roots: list[str]) -> tuple[str, str]:
    if not isinstance(raw, str) or not raw.strip() or len(raw) > 4096:
        raise ValueError("Geçersiz yol.")
    if file_bad_char(raw.strip(), lines=False):
        raise ValueError("Yolda görünmeyen veya yön değiştiren karakterler var.")
    text = os.path.expanduser(os.path.expandvars(raw.strip()))
    candidates = [text] if os.path.isabs(text) else [os.path.join(root, text) for root in roots]
    candidates.sort(key=lambda p: not os.path.lexists(p))
    for cand in candidates:
        cand_path = Path(cand)
        if cand_path.exists() and _is_reparse_or_link(cand_path):
            continue
        try:
            real = os.path.realpath(cand)
        except OSError:
            raise ValueError("Yol çözümlenemedi; bu arada değişmiş olabilir.") from None
        p_real = Path(real)
        for root in roots:
            p_root = Path(root)
            try:
                p_real.relative_to(p_root)
            except ValueError:
                continue
            _assert_safe_segments(p_real, p_root)
            return real, root
    raise ValueError("Bu yol izin verilen klasörlerin dışında.")


def _read_regular_utf8(path: Path, limit: int) -> tuple[str, str]:
    if not path.exists():
        raise ValueError("Dosya bulunamadı.")
    if _is_reparse_or_link(path):
        raise ValueError("Sembolik bağlantı açılamaz.")
    if not path.is_file():
        raise ValueError("Bu bir dosya değil.")
    st = path.stat()
    if st.st_size > limit:
        raise ValueError("Dosya çok büyük.")
    data = path.read_bytes()
    if len(data) > limit:
        raise ValueError("Dosya çok büyük.")
    if b"\x00" in data:
        raise ValueError("Bu bir metin dosyası değil.")
    try:
        return data.decode("utf-8"), hashlib.sha256(data).hexdigest()
    except UnicodeDecodeError:
        raise ValueError("Bu bir metin dosyası değil.") from None


def file_list(raw: Any, roots: list[str]) -> dict[str, Any]:
    path_str, _ = file_path(raw, roots) if raw else (roots[0], roots[0])
    folder = Path(path_str)
    if not folder.is_dir():
        raise ValueError("Bu bir klasör değil.")
    entries = []
    for item in sorted(folder.iterdir(), key=lambda p: (not p.is_dir(), p.name.casefold())):
        if file_name_closed(item.name) or file_bad_char(item.name, lines=False) or _is_reparse_or_link(item):
            continue
        kind = "dir" if item.is_dir() else "file"
        size = 0
        if kind == "file":
            with contextlib.suppress(OSError):
                size = item.stat().st_size
        entries.append({"name": item.name, "kind": kind, "size": size})
        if len(entries) >= 120:
            break
    return {"path": str(folder), "entries": entries}


def file_find(raw: Any, roots: list[str]) -> dict[str, Any]:
    pattern = str(raw or "").strip()
    if not pattern or len(pattern) > 200:
        raise ValueError("Geçersiz arama deseni.")
    folded_pat = file_fold(pattern)
    has_glob = any(c in folded_pat for c in ("*", "?", "["))
    matches: list[dict[str, Any]] = []
    for root in roots:
        p_root = Path(root)
        for cur_dir, dirs, files in os.walk(root):
            cur_p = Path(cur_dir)
            dirs[:] = sorted(
                d for d in dirs
                if d not in FILE_SKIP_DIRS and not file_name_closed(d) and not _is_reparse_or_link(cur_p / d)
            )
            for fname in sorted(files):
                if file_name_closed(fname) or file_bad_char(fname, lines=False):
                    continue
                fp = cur_p / fname
                if _is_reparse_or_link(fp):
                    continue
                fn_folded = file_fold(fname)
                ok = fnmatch.fnmatchcase(fn_folded, folded_pat) if has_glob else (folded_pat in fn_folded)
                if ok:
                    matches.append({"path": str(fp), "name": fname})
                    if len(matches) >= 80:
                        return {"matches": matches, "truncated": True}
    return {"matches": matches, "truncated": False}


def file_read(raw: Any, offset: Any, roots: list[str]) -> dict[str, Any]:
    path_str, _ = file_path(raw, roots)
    text, sha = _read_regular_utf8(Path(path_str), FILE_READ_MAX)
    try:
        start = max(0, int(offset or 0))
    except (TypeError, ValueError):
        start = 0
    chunk = text[start : start + FILE_READ_CHARS]
    return {
        "path": path_str,
        "sha256": sha,
        "offset": start,
        "nextOffset": start + len(chunk),
        "totalChars": len(text),
        "truncated": (start + len(chunk)) < len(text),
        "content": chunk,
    }


def _file_backup(data: bytes, digest: str, name: str) -> str:
    FILE_BACKUPS.mkdir(parents=True, exist_ok=True)
    safe_name = re.sub(r"[^A-Za-z0-9._-]", "_", name)[:48] or "file"
    target = FILE_BACKUPS / f"{time.strftime('%Y%m%d-%H%M%S')}-{digest[:10]}-{safe_name}"
    target.write_bytes(data)
    with contextlib.suppress(OSError):
        old = sorted(FILE_BACKUPS.iterdir(), key=lambda p: p.stat().st_mtime, reverse=True)
        for p in old[FILE_BACKUPS_KEPT:]:
            p.unlink(missing_ok=True)
    return str(target)


def _file_prepare_change(arguments: dict[str, Any], roots: list[str]) -> dict[str, Any]:
    path_str, root_str = file_path(arguments.get("path"), roots)
    p = Path(path_str)
    if p.exists():
        raw_bytes = p.read_bytes()
        if b"\x00" in raw_bytes or len(raw_bytes) > FILE_EDIT_MAX:
            raise ValueError("Bu dosya düzenlenemez (ikili veya çok büyük).")
        before, sha = _read_regular_utf8(p, FILE_EDIT_MAX)
        exists = True
    else:
        before, sha, raw_bytes, exists = "", "", b"", False

    edit_mode = "write" if "content" in arguments and arguments.get("content") is not None else "replace"
    if edit_mode == "write":
        after = str(arguments.get("content") or "")
        if len(after) > FILE_NEW_TEXT_MAX:
            raise ValueError("Yeni içerik çok uzun.")
    else:
        old_s = str(arguments.get("oldText") or "")
        new_s = str(arguments.get("newText") or "")
        if not old_s or len(old_s) > FILE_OLD_TEXT_MAX or len(new_s) > FILE_NEW_TEXT_MAX:
            raise ValueError("Değiştirilecek metin geçersiz veya çok uzun.")
        count = before.count(old_s)
        if count == 0:
            raise ValueError("Aranan metin dosyada bulunamadı.")
        if count > 1:
            raise ValueError("Aranan metin birden çok yerde geçiyor; daha belirgin bir parça seçin.")
        after = before.replace(old_s, new_s, 1)

    bad = file_bad_char(after, lines=True)
    if bad:
        raise ValueError(f"İçerikte izin verilmeyen kontrol karakteri var ({bad}).")
    if after == before:
        raise ValueError("Dosyada bir değişiklik yok.")

    diff_lines = list(
        difflib.unified_diff(
            before.splitlines(keepends=True),
            after.splitlines(keepends=True),
            fromfile=f"a/{p.name}",
            tofile=f"b/{p.name}",
            n=3,
        )
    )
    diff_text = "".join(diff_lines)
    if len(diff_text) > FILE_DIFF_MAX:
        diff_text = diff_text[:FILE_DIFF_MAX] + "\n... [diff kısaltıldı]\n"

    return {
        "path": path_str,
        "root": root_str,
        "exists": exists,
        "sha256": sha,
        "raw": raw_bytes,
        "after": after,
        "diff": diff_text,
        "edit_mode": edit_mode,
    }


def file_tool(identifier: str) -> dict[str, Any]:
    try:
        arguments = json.loads(identifier)
    except (TypeError, ValueError):
        raise ValueError("Geçersiz istek.") from None
    if not isinstance(arguments, dict):
        raise ValueError("Geçersiz istek.")
    roots = file_roots(arguments.get("roots"))
    tool = arguments.get("tool")
    if tool == "list":
        return {"tool": tool, **file_list(arguments.get("path"), roots)}
    if tool == "find":
        return {"tool": tool, **file_find(arguments.get("name"), roots)}
    if tool == "read":
        return {"tool": tool, **file_read(arguments.get("path"), arguments.get("offset"), roots)}
    if tool == "prepare":
        change = _file_prepare_change(arguments, roots)
        return {
            "tool": tool,
            "path": change["path"],
            "exists": change["exists"],
            "sha256": change["sha256"],
            "diff": change["diff"],
            "mode": change["edit_mode"],
        }
    raise ValueError("Desteklenmeyen dosya aracı.")


def file_apply(identifier: str) -> dict[str, Any]:
    try:
        arguments = json.loads(identifier)
    except (TypeError, ValueError):
        raise ValueError("Geçersiz istek.") from None
    if not isinstance(arguments, dict):
        raise ValueError("Geçersiz istek.")
    roots = file_roots(arguments.get("roots"))
    change = _file_prepare_change(arguments, roots)
    if change["sha256"] != str(arguments.get("sha256") or ""):
        raise ValueError("Dosya onay kartından sonra değişti. Yazılmadı.")
    target = Path(change["path"])
    target.parent.mkdir(parents=True, exist_ok=True)
    _assert_safe_segments(target.parent, Path(change["root"]))
    backup = _file_backup(change["raw"], change["sha256"], target.name) if change["exists"] else ""
    tmp = target.parent / f".island-{secrets.token_hex(6)}.tmp"
    try:
        tmp.write_bytes(change["after"].encode("utf-8"))
        os.replace(tmp, target)
    except BaseException:
        with contextlib.suppress(OSError):
            tmp.unlink(missing_ok=True)
        raise
    return {"items": [], "applied": True, "path": change["path"], "backup": backup}


def _resolve_exec_cwd(requested: str = "", roots: list[str] | None = None) -> str:
    for cand in [requested, *(roots or []), str(HOME)]:
        if cand and os.path.isdir(cand):
            return os.path.realpath(cand)
    return str(HOME)


def assistant_exec(identifier: str = "") -> dict[str, Any]:
    try:
        req = json.loads(identifier) if identifier else {}
    except (TypeError, ValueError):
        raise ValueError("Geçersiz komut isteği.") from None
    if not isinstance(req, dict):
        raise ValueError("Geçersiz komut isteği.")
    cmd = req.get("command")
    if not isinstance(cmd, str) or not cmd.strip():
        raise ValueError("Çalıştırılacak komut boş olamaz.")
    if len(cmd) > 4000:
        raise ValueError("Komut çok uzun.")
    if any(re.search(pat, cmd, re.I) for pat in _BLOCKED_EXEC_PATTERNS):
        raise ValueError("Güvenlik kuralı: yıkıcı sistem komutu veya gizli anahtar erişimi engellendi.")
    roots = req.get("roots") if isinstance(req.get("roots"), list) else None
    cwd = _resolve_exec_cwd(str(req.get("cwd") or ""), roots)
    if IS_WINDOWS:
        pwsh = resolve_bin("pwsh")
        ps = pwsh if shutil.which("pwsh") else resolve_bin("powershell")
        args = [ps, "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", cmd]
    else:
        args = ["/usr/bin/bash", "-lc", cmd]
    try:
        proc = subprocess.run(
            args,
            cwd=cwd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=25,
            stdin=subprocess.DEVNULL,
            creationflags=CREATE_NO_WINDOW,
        )
        return {
            "exitCode": proc.returncode,
            "cwd": cwd,
            "stdout": (proc.stdout or "")[:12000],
            "stderr": (proc.stderr or "")[:6000],
            "items": [],
        }
    except subprocess.TimeoutExpired as exc:
        out = exc.stdout.decode("utf-8", errors="replace")[:4000] if isinstance(exc.stdout, bytes) else str(exc.stdout or "")[:4000]
        return {"exitCode": 124, "cwd": cwd, "stdout": out, "stderr": "Komut 25 saniye zaman aşımına uğradı.", "items": []}


def _validate_public_url(raw_url: str) -> str:
    url = str(raw_url or "").strip()
    if not url or len(url) > 2048:
        raise ValueError("Geçersiz URL.")
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme not in ("http", "https") or not parsed.netloc:
        raise ValueError("Sadece http:// veya https:// adresleri okunabilir.")
    host = (parsed.hostname or "").strip().lower()
    if not host or host in ("localhost", "localhost.localdomain") or host.endswith(".local"):
        raise ValueError("Yerel ağ veya cihaz adresleri güvenlik nedeniyle engellendi.")
    ip = None
    with contextlib.suppress(ValueError):
        ip = ipaddress.ip_address(host)
    if ip is not None and (ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved or ip.is_multicast or ip.is_unspecified):
        raise ValueError("Özel/yerel IP adresleri engellendi.")
    return url


def _html_to_text(raw_html: str) -> tuple[str, str]:
    title_m = re.search(r"<title[^>]*>(.*?)</title>", raw_html, re.S | re.I)
    title = html.unescape(re.sub(r"\s+", " ", title_m.group(1))).strip()[:140] if title_m else ""
    body = re.sub(r"(?is)<(?:script|style|noscript|svg|head)[^>]*>.*?</(?:script|style|noscript|svg|head)>", " ", raw_html)
    body = re.sub(r"(?is)</?(?:p|div|li|tr|h[1-6]|br|section|article|header|footer|blockquote)[^>]*>", "\n", body)
    body = re.sub(r"(?is)<[^>]+>", " ", body)
    body = html.unescape(body)
    lines = [re.sub(r"\s+", " ", ln).strip() for ln in body.splitlines()]
    cleaned = "\n".join(ln for ln in lines if ln)
    return title, cleaned[:12000]


def web_tool(identifier: str) -> dict[str, Any]:
    try:
        arguments = json.loads(identifier)
    except (TypeError, ValueError):
        raise ValueError("Geçersiz web isteği.") from None
    if not isinstance(arguments, dict):
        raise ValueError("Geçersiz web isteği.")
    tool = str(arguments.get("tool") or "").strip()
    headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"}

    if tool == "web_search":
        query = str(arguments.get("query") or "").strip()
        if not query or len(query) > 400:
            raise ValueError("Arama sorgusu geçersiz.")
        q_enc = urllib.parse.quote_plus(query)
        results: list[dict[str, Any]] = []
        seen_urls: set[str] = set()

        def _add(title_s: str, url_s: str, snip_s: str, source: str) -> None:
            u = str(url_s or "").strip()
            if not u or u in seen_urls:
                return
            seen_urls.add(u)
            results.append({"title": str(title_s or "")[:140], "url": u, "snippet": str(snip_s or "")[:300], "source": source})

        with contextlib.suppress(Exception):
            req = urllib.request.Request(f"https://api.duckduckgo.com/?q={q_enc}&format=json&no_html=1&skip_disambig=1", headers=headers)
            with urllib.request.urlopen(req, timeout=7) as resp:
                ddg = json.loads(resp.read(256 * 1024).decode("utf-8", errors="replace"))
            if ddg.get("AbstractText") and ddg.get("AbstractURL"):
                _add(ddg.get("Heading") or query, ddg["AbstractURL"], ddg["AbstractText"], "duckduckgo")
            for rel in (ddg.get("RelatedTopics") or [])[:4]:
                if isinstance(rel, dict) and rel.get("FirstURL") and rel.get("Text"):
                    _add(rel["Text"].split(" - ")[0], rel["FirstURL"], rel["Text"], "duckduckgo")

        for lang in ("tr", "en"):
            if len(results) >= 7:
                break
            with contextlib.suppress(Exception):
                wp_url = f"https://{lang}.wikipedia.org/w/api.php?action=query&list=search&srsearch={q_enc}&srlimit=3&format=json"
                req = urllib.request.Request(wp_url, headers=headers)
                with urllib.request.urlopen(req, timeout=7) as resp:
                    wp = json.loads(resp.read(256 * 1024).decode("utf-8", errors="replace"))
                for hit in ((wp.get("query") or {}).get("search") or []):
                    t = str(hit.get("title") or "").strip()
                    if not t:
                        continue
                    snip = html.unescape(re.sub(r"<[^>]+>", "", str(hit.get("snippet") or ""))).strip()
                    _add(t, f"https://{lang}.wikipedia.org/wiki/" + urllib.parse.quote(t.replace(" ", "_")), snip, f"wikipedia-{lang}")

        if len(results) < 7:
            with contextlib.suppress(Exception):
                ddg_headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0"}
                req = urllib.request.Request(f"https://html.duckduckgo.com/html/?q={q_enc}&kp=-2", headers=ddg_headers)
                with urllib.request.urlopen(req, timeout=7) as resp:
                    if getattr(resp, "status", 200) == 200:
                        raw_ddg = resp.read(512 * 1024).decode("utf-8", errors="replace")
                        low = raw_ddg[:4000].lower()
                        if not any(k in low for k in ("anomaly", "captcha", "verify you are human", "robot")):
                            for m in re.finditer(r'<a[^>]+class="[^"]*result__a[^"]*"[^>]+href="([^"]+)"[^>]*>(.*?)</a>', raw_ddg, re.S | re.I):
                                raw_href, raw_title = m.group(1), m.group(2)
                                if "uddg=" in raw_href:
                                    qs = urllib.parse.parse_qs(urllib.parse.urlparse(html.unescape(raw_href)).query)
                                    real_url = (qs.get("uddg") or [""])[0]
                                else:
                                    real_url = html.unescape(raw_href)
                                if real_url.startswith("//"):
                                    real_url = "https:" + real_url
                                title_clean = html.unescape(re.sub(r"<[^>]+>", "", raw_title)).strip()
                                snip_m = re.search(r'<a[^>]+class="[^"]*result__snippet[^"]*"[^>]*>(.*?)</a>', raw_ddg[m.end() : m.end() + 1800], re.S | re.I)
                                snip_clean = html.unescape(re.sub(r"<[^>]+>", "", snip_m.group(1))).strip() if snip_m else ""
                                if real_url.startswith(("http://", "https://")) and "duckduckgo.com/y.js" not in real_url and title_clean:
                                    _add(title_clean, real_url, snip_clean, "duckduckgo-web")
                                if len(results) >= 8:
                                    break
        return {"tool": tool, "query": query, "results": results[:8]}

    if tool == "web_fetch":
        try:
            url = _validate_public_url(str(arguments.get("url") or ""))
        except ValueError as exc:
            return {"tool": tool, "error": str(exc)}
        req = urllib.request.Request(url, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=10) as resp:
                status = getattr(resp, "status", 200)
                raw = resp.read(512 * 1024).decode("utf-8", errors="replace")
        except Exception as exc:
            return {"tool": tool, "error": f"Sayfa okunamadı: {exc}"}
        title, text = _html_to_text(raw)
        low = (title + " " + text[:600]).lower()
        if status == 202 or any(k in low for k in ("confirm you are not a robot", "verify you are human", "g-recaptcha", "cf-turnstile", "attention required! | cloudflare")):
            return {"tool": tool, "url": url, "blocked": True, "error": "Bu sayfa bot doğrulaması / CAPTCHA koruması arkasında; otomatik geçilemez."}
        return {"tool": tool, "url": url, "title": title, "content": text}

    raise ValueError("Desteklenmeyen web aracı.")


def _read_browser_ctl() -> dict[str, Any] | None:
    if not BROWSER_CTL_FILE.is_file():
        return None
    try:
        data = json.loads(BROWSER_CTL_FILE.read_text(encoding="utf-8"))
        if isinstance(data, dict) and int(data.get("port") or 0) > 0 and str(data.get("token") or ""):
            return data
    except Exception:
        pass
    return None


def _send_browser_cmd(payload: dict[str, Any], timeout: float = 12.0) -> dict[str, Any]:
    ctl = _read_browser_ctl()
    if not ctl:
        raise OSError("Tarayıcı kontrol bilgisi yok")
    req_obj = dict(payload)
    req_obj["token"] = ctl["token"]
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.settimeout(timeout)
    try:
        s.connect((str(ctl.get("host") or "127.0.0.1"), int(ctl["port"])))
        s.sendall((json.dumps(req_obj, ensure_ascii=False) + "\n").encode("utf-8"))
        chunks = []
        while True:
            data = s.recv(65536)
            if not data:
                break
            chunks.append(data)
            if b"\n" in data:
                break
        raw = b"".join(chunks).decode("utf-8", errors="replace").strip()
        return json.loads(raw) if raw else {"ok": False, "error": "Tarayıcı yanıt vermedi."}
    finally:
        s.close()


def _launch_browser(initial_url: str, new_tab: bool = False, vw: int = 0, vh: int = 0) -> dict[str, Any]:
    with contextlib.suppress(OSError):
        BROWSER_CTL_FILE.unlink(missing_ok=True)
    if getattr(sys, "frozen", False):
        cmd_args = [sys.executable, "--island-browser", "__restore__"]
    else:
        cmd_args = [sys.executable, str(BROWSER_SCRIPT), "__restore__"]
    if vw >= 240 and vh >= 180:
        cmd_args.append(f"--viewport={int(vw)}x{int(vh)}")
    kwargs: dict[str, Any] = {
        "stdin": subprocess.DEVNULL,
        "stdout": subprocess.DEVNULL,
        "stderr": subprocess.DEVNULL,
        "creationflags": CREATE_NO_WINDOW,
    }
    if not IS_WINDOWS:
        kwargs["start_new_session"] = True
    subprocess.Popen(cmd_args, **kwargs)
    deadline = time.monotonic() + 7.0
    while time.monotonic() < deadline:
        if BROWSER_CTL_FILE.is_file():
            try:
                res = _send_browser_cmd({"cmd": "ping"}, timeout=1.5)
                if res.get("running"):
                    open_req: dict[str, Any] = {"cmd": "open", "url": initial_url, "new_tab": bool(new_tab)}
                    if vw >= 240 and vh >= 180:
                        open_req["viewportW"] = int(vw)
                        open_req["viewportH"] = int(vh)
                    loaded = _send_browser_cmd(open_req, timeout=10.0)
                    return {"items": [], "ok": True, **loaded}
            except OSError:
                pass
        time.sleep(0.12)
    return {"items": [], "ok": False, "error": "Dahili tarayıcı başlatılamadı."}


def browser_tool(identifier: str) -> dict[str, Any]:
    try:
        arguments = json.loads(identifier)
    except (TypeError, ValueError):
        raise ValueError("Geçersiz tarayıcı isteği.") from None
    if not isinstance(arguments, dict):
        raise ValueError("Geçersiz tarayıcı isteği.")
    cmd = str(arguments.get("cmd") or "").strip().lower()
    try:
        vw = int(round(float(arguments.get("viewportW") or arguments.get("width") or 0)))
        vh = int(round(float(arguments.get("viewportH") or arguments.get("height") or 0)))
    except (TypeError, ValueError):
        vw, vh = 0, 0

    if cmd == "status":
        if not BROWSER_CTL_FILE.is_file():
            return {"items": [], "running": False}
        try:
            st_req: dict[str, Any] = {"cmd": "status"}
            if vw >= 240 and vh >= 180:
                st_req["viewportW"] = vw
                st_req["viewportH"] = vh
            res = _send_browser_cmd(st_req, timeout=2.0)
            return {"items": [], **res}
        except OSError:
            with contextlib.suppress(OSError):
                BROWSER_CTL_FILE.unlink(missing_ok=True)
            return {"items": [], "running": False}

    if BROWSER_CTL_FILE.is_file():
        try:
            res = _send_browser_cmd(arguments, timeout=14.0)
            return {"items": [], **res}
        except OSError:
            with contextlib.suppress(OSError):
                BROWSER_CTL_FILE.unlink(missing_ok=True)

    if cmd in ("open", "show"):
        initial = str(arguments.get("url") or "").strip() or "__restore__"
        return _launch_browser(initial, new_tab=bool(arguments.get("new_tab")), vw=vw, vh=vh)
    if cmd == "type" and str(arguments.get("text") or "").strip():
        q = urllib.parse.quote_plus(str(arguments.get("text") or "").strip())
        return _launch_browser("https://www.google.com/search?q=" + q + "&safe=off", vw=vw, vh=vh)
    return {"items": [], "ok": False, "closed": True, "error": "Dahili tarayıcı şu an kapalı (açık sayfa yok). Açmak için browser_open kullan."}
