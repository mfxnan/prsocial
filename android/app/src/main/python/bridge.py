"""Jembatan UI Android MISI·KU <-> mesin pr_social_follow (multi-bot).

Tiap bot = satu akun IG + cookie platform sendiri, jalan di thread
sendiri dengan aturan ritme/feedback->like yang sama. Proxy pool
dibagi semua bot (satu proxy hanya untuk satu bot, thread-safe).
Cookie dan proxies.txt hanya di folder privat aplikasi.
"""
import json
import os
import queue
import re
import threading
import traceback

import pr_social_follow as core
from pr_social_logging import redact_text, setup_logging

_sessions = {}          # bot_id -> stop_evt
_pool = None
_pool_key = None
_lock = threading.Lock()


def _parse_cookie(raw):
    raw = (raw or "").strip()
    if not raw:
        return {}
    if raw.startswith("{") or raw.startswith("["):
        try:
            return core._cookies_from_json(json.loads(raw))
        except Exception:
            return {}
    out = {}
    for part in re.split(r"[;\n]", raw):
        if "=" in part:
            k, v = part.split("=", 1)
            if k.strip():
                out[k.strip()] = v.strip()
    return out


def _shared_pool(workdir, proxies_text):
    """Pool bersama semua bot; dimuat ulang bila daftar proxy berubah
    dan tidak ada bot berjalan."""
    global _pool, _pool_key
    text = (proxies_text or "").strip()
    with _lock:
        if _pool is not None and _pool_key == text:
            return _pool
        if _sessions and _pool is not None:
            return _pool  # jangan ganti pool di tengah jalan
        proxies_path = os.path.join(workdir, "proxies.txt")
        with open(proxies_path, "w") as f:
            f.write(text + "\n")
        _pool, _invalid = core.load_proxy_pool(proxies_path)
        _pool_key = text
        return _pool


def stop(bot_id):
    with _lock:
        evt = _sessions.get(str(bot_id))
    if evt is not None:
        evt.set()


def stop_all():
    with _lock:
        evts = list(_sessions.values())
    for evt in evts:
        evt.set()


def run_bot(bot_id, workdir, pr_cookie, ig_cookie, daily_target,
            task_delay, rest_every, rest_minutes, task_mode,
            proxies_text, single_proxy, callback):
    """Blocking per bot; jalankan dari thread latar Java.
    Semua error ditangkap dan dikirim ke log UI, tidak pernah
    melempar keluar (yang bisa membunuh aplikasi)."""
    try:
        return _run_bot(bot_id, workdir, pr_cookie, ig_cookie,
                        daily_target, task_delay, rest_every,
                        rest_minutes, task_mode, proxies_text,
                        single_proxy, callback)
    except Exception:
        try:
            callback.onLog(str(bot_id), "[fail] error bot:\n"
                           + redact_text(traceback.format_exc()))
        except Exception:
            pass
        return "error"


def _run_bot(bot_id, workdir, pr_cookie, ig_cookie, daily_target,
             task_delay, rest_every, rest_minutes, task_mode,
             proxies_text, single_proxy, callback):
    bot_id = str(bot_id)
    os.makedirs(workdir, exist_ok=True)
    setup_logging(log_file=os.path.join(workdir, "pr_social_debug.log"),
                  console=False)

    def emit(msg):
        try:
            callback.onLog(bot_id, redact_text(str(msg)))
        except Exception:
            pass

    pr = _parse_cookie(pr_cookie)
    ig = _parse_cookie(ig_cookie)
    if not pr.get("token") or not pr.get("door"):
        emit("[fail] cookie platform belum lengkap (butuh token + door)")
        return "cookie platform belum lengkap"
    if not ig.get("sessionid") or not ig.get("ds_user_id"):
        emit("[fail] cookie Instagram belum lengkap "
             "(butuh sessionid + ds_user_id)")
        return "cookie Instagram belum lengkap"

    bot_dir = os.path.join(workdir, "bots", bot_id)
    ig_dir = os.path.join(bot_dir, "ig_cookies")
    os.makedirs(ig_dir, exist_ok=True)
    with open(os.path.join(bot_dir, "cookies.json"), "w") as f:
        json.dump(pr, f)
    with open(os.path.join(ig_dir, "ig_utama.json"), "w") as f:
        json.dump(ig, f)

    acc = core.IGAccount(label=f"bot{bot_id}", cookies=ig,
                         ds_user_id=ig.get("ds_user_id", ""))
    try:
        proxy = core.normalize_proxy(single_proxy or "")
    except ValueError as e:
        emit(f"[fail] proxy tidak valid: {e}")
        return "proxy tidak valid"
    pool = None if proxy else _shared_pool(workdir, proxies_text)

    cfg = core.Config(
        token=pr["token"], door=pr["door"], accounts=[acc],
        ig_dir=ig_dir, daily_target=int(daily_target or 0),
        task_delay=float(task_delay or 0),
        rest_every=int(rest_every or 0),
        rest_minutes=float(rest_minutes or 0),
        task_mode=task_mode or "both", max_pages=10, proxy=proxy,
        proxy_pool_file="", proxy_pool=pool)
    log_q = queue.Queue()
    stats = {}
    stop_evt = threading.Event()
    with _lock:
        _sessions[bot_id] = stop_evt
    def _worker():
        try:
            core.run_executor(cfg, log_q, stats, stop_evt)
        except Exception:
            log_q.put("[fail] error executor:\n"
                      + redact_text(traceback.format_exc()))

    worker = threading.Thread(target=_worker, daemon=True)
    worker.start()
    try:
        while worker.is_alive():
            try:
                emit(log_q.get(timeout=0.3))
            except queue.Empty:
                pass
        while not log_q.empty():
            emit(log_q.get_nowait())
    finally:
        with _lock:
            _sessions.pop(bot_id, None)
    return json.dumps(stats)
