#!/usr/bin/env bash
# Sambungkan bot Telegram ke Vibe-Trading.
# Pakai:  sudo bash pasang_telegram.sh
#   - Token bot: buat bot BARU di @BotFather (jangan pakai token bot yang sudah dipakai program lain)
#   - ID Telegram: angka, lihat lewat bot @userinfobot
set -euo pipefail
hijau() { printf '\033[32m%s\033[0m\n' "$*"; }
merah() { printf '\033[31m%s\033[0m\n' "$*"; }

[ "$(id -u)" -eq 0 ] || { merah "Jalankan dengan sudo:  sudo bash $0"; exit 1; }
DIR_INSTAL="${DIR_INSTAL:-/opt/vibe-trading}"
cd "$DIR_INSTAL"
DC="docker compose -f docker-compose.yml -f docker-compose.kantor.yml"

TG_TOKEN="${1:-}"; TG_ID="${2:-}"
if [ -z "$TG_TOKEN" ]; then
  echo "Tempel TOKEN bot dari @BotFather lalu Enter (tidak terlihat saat ditempel):"
  read -rsp "Token bot: " TG_TOKEN </dev/tty; echo
fi
TG_TOKEN="${TG_TOKEN//[[:space:]]/}"
if ! [[ "$TG_TOKEN" =~ ^[0-9]{6,}:[A-Za-z0-9_-]{30,}$ ]]; then
  merah "Format token tidak cocok (contoh bentuk: 123456789:ABCdef...). Ulangi dan salin token dengan lengkap."
  exit 1
fi
hijau "Token terbaca: ${TG_TOKEN%%:*}:****"

if [ -z "$TG_ID" ]; then
  read -rp "ID Telegram Anda (angka dari @userinfobot): " TG_ID </dev/tty
fi
TG_ID="${TG_ID//[^0-9]/}"
[ -n "$TG_ID" ] || { merah "ID Telegram harus berupa angka."; exit 1; }

$DC exec -T -e TG_TOKEN="$TG_TOKEN" -e TG_ID="$TG_ID" vibe-trading python - <<'PY'
import json, os, pathlib
p = pathlib.Path.home() / ".vibe-trading" / "agent.json"
data = json.loads(p.read_text()) if p.exists() else {}
ch = data.setdefault("channels", {})
ch.setdefault("replyTimeoutS", 1800)
tg = ch.setdefault("telegram", {})
tg.update({"enabled": True, "token": os.environ["TG_TOKEN"], "allow_from": [os.environ["TG_ID"]]})
p.write_text(json.dumps(data, indent=2))
os.chmod(p, 0o600)
print("Konfigurasi Telegram disimpan.")
PY
unset TG_TOKEN

hijau "Menyalakan ulang Vibe-Trading ..."
$DC restart vibe-trading >/dev/null
for _ in $(seq 1 24); do
  curl -fsS -m 3 http://127.0.0.1:8899/health >/dev/null 2>&1 && break
  sleep 5
done
sleep 5
echo
$DC logs --tail 200 vibe-trading 2>&1 | grep -i telegram | tail -5 || true
echo
hijau "SELESAI. Buka Telegram, cari bot Anda, tekan START, lalu kirim pesan, misalnya:"
echo "   Berapa harga ETH sekarang?"
echo "Kalau bot diam lebih dari 2 menit, kirim hasil perintah ini ke Claude:"
echo "   cd $DIR_INSTAL && $DC logs --tail 40 vibe-trading | grep -i -E 'telegram|channel|error'"
