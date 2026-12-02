#!/usr/bin/env bash
# Sambungkan bot Telegram ke Vibe-Trading (opsional).
# Pakai:  sudo bash pasang_telegram.sh <TOKEN_DARI_BOTFATHER> <ID_TELEGRAM_ANDA>
#   - Token: buat bot baru di @BotFather (jangan pakai token bot yang sudah dipakai program lain)
#   - ID Telegram: angka, bisa dilihat lewat bot @userinfobot
set -euo pipefail
if [ $# -ne 2 ]; then
  echo "Pakai: sudo bash pasang_telegram.sh <TOKEN_BOT> <ID_TELEGRAM>"; exit 1
fi
DIR_INSTAL="${DIR_INSTAL:-/opt/vibe-trading}"
cd "$DIR_INSTAL"
DC="docker compose -f docker-compose.yml -f docker-compose.kantor.yml"

$DC exec -T -e TG_TOKEN="$1" -e TG_ID="$2" vibe-trading python - <<'PY'
import json, os, pathlib
p = pathlib.Path.home() / ".vibe-trading" / "agent.json"
data = json.loads(p.read_text()) if p.exists() else {}
ch = data.setdefault("channels", {})
tg = ch.setdefault("telegram", {})
tg.update({"enabled": True, "token": os.environ["TG_TOKEN"], "allow_from": [os.environ["TG_ID"]]})
p.write_text(json.dumps(data, indent=2))
os.chmod(p, 0o600)
print("agent.json diperbarui:", p)
PY

$DC restart vibe-trading
echo "Selesai. Tunggu ±1 menit, lalu kirim pesan ke bot Telegram Anda."
echo "Kalau bot diam, cek:  sudo bash cek.sh log"
