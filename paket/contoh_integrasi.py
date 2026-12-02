#!/usr/bin/env python3
"""Contoh: web app kantor virtual bertanya ke Vibe-Trading lewat API.

Pakai:
    export VT_URL=http://127.0.0.1:8899
    export VT_KEY=isi_API_AUTH_KEY_dari_file_env
    python3 contoh_integrasi.py analis "Backtest MA 20/50 BTC-USDT 2025, bandingkan beli-tahan"
    python3 contoh_integrasi.py rutin  "Ringkas kondisi BTC, ETH, SOL hari ini dalam 5 poin"

Peran "analis" memakai DeepSeek V4 Pro, peran "rutin" memakai DeepSeek V4 Flash.
Hanya butuh Python 3 standar (tanpa pip install).
"""
import json
import os
import sys
import threading
import time
import urllib.error
import urllib.request

VT_URL = os.environ.get("VT_URL", "http://127.0.0.1:8899").rstrip("/")
VT_KEY = os.environ.get("VT_KEY", "")

MODEL_PER_PERAN = {
    "analis": {"provider": "deepseek", "model": "deepseek-v4-pro"},
    "rutin": {"provider": "deepseek", "model": "deepseek-v4-flash"},
}
# Kalau nanti punya API key Claude, ganti baris "analis" di atas menjadi:
#   "analis": {"provider": "anthropic", "model": "claude-sonnet-5-5", "reasoning_effort": "medium"},

BATAS_TUNGGU_DETIK = 900
# Nama event akhir (versi baru: run.*, versi lama: attempt.*)
SELESAI = {"run.completed", "run.failed", "run.cancelled",
           "attempt.completed", "attempt.failed", "attempt.cancelled"}  # backtest bisa makan waktu beberapa menit


def panggil(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(VT_URL + path, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    if VT_KEY:
        req.add_header("Authorization", f"Bearer {VT_KEY}")
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return json.loads(resp.read() or b"null")
    except urllib.error.HTTPError as e:
        raise SystemExit(f"Error {e.code} dari Vibe-Trading: {e.read().decode(errors='replace')}")
    except urllib.error.URLError as e:
        raise SystemExit(f"Tidak bisa terhubung ke {VT_URL}: {e.reason}")


def tanya(peran, pertanyaan):
    sesi = panggil("POST", "/sessions", {
        "title": f"[{peran}] {pertanyaan[:60]}",
        "config": {"model_selection": MODEL_PER_PERAN[peran]},
    })
    sid = sesi["session_id"]
    # Buka aliran event DULU (di thread terpisah), baru kirim pertanyaan,
    # supaya event "selesai"/"gagal" yang datang cepat tidak terlewat.
    hasil = {}
    pembaca = threading.Thread(target=lambda: hasil.update(r=tunggu_selesai(sid)), daemon=True)
    pembaca.start()
    time.sleep(1)
    panggil("POST", f"/sessions/{sid}/messages", {"content": pertanyaan})
    pembaca.join(BATAS_TUNGGU_DETIK + 5)
    status, info = hasil.get("r", ("timeout", None))
    if status == "failed":
        return sid, f"GAGAL: {info}"
    if status == "timeout":
        return sid, "(Belum selesai setelah batas waktu; cek sesi ini di Web UI.)"
    pesan = panggil("GET", f"/sessions/{sid}/messages?limit=200")
    jawaban = [m["content"] for m in pesan if m["role"] == "assistant"]
    return sid, jawaban[-1] if jawaban else (info or "(Selesai tanpa teks jawaban.)")


def tunggu_selesai(sid):
    """Baca aliran event (SSE) sampai giliran ini selesai atau gagal."""
    req = urllib.request.Request(f"{VT_URL}/sessions/{sid}/events")
    if VT_KEY:
        req.add_header("Authorization", f"Bearer {VT_KEY}")
    batas = time.time() + BATAS_TUNGGU_DETIK
    event = None
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            for baris in resp:
                if time.time() > batas:
                    return "timeout", None
                baris = baris.decode(errors="replace").strip()
                if baris.startswith("event:"):
                    event = baris[6:].strip()
                elif baris.startswith("data:") and event in SELESAI:
                    data = json.loads(baris[5:].strip() or "{}")
                    if event.endswith(".completed"):
                        return "completed", data.get("summary")
                    return "failed", data.get("error") or data.get("summary") or event
    except (urllib.error.URLError, TimeoutError) as e:
        return "failed", f"aliran event terputus: {e}"
    return "timeout", None


if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[1] not in MODEL_PER_PERAN:
        raise SystemExit(__doc__)
    sid, jawaban = tanya(sys.argv[1], " ".join(sys.argv[2:]))
    print(f"Sesi: {sid}\n")
    print(jawaban)
