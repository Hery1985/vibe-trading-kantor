#!/usr/bin/env bash
# Cek kesehatan Vibe-Trading dan tes kedua model AI.
# Pakai:  sudo bash cek.sh          (cek status + tes model)
#         sudo bash cek.sh log      (lihat 80 baris log terakhir)
set -uo pipefail
DIR_INSTAL="${DIR_INSTAL:-/opt/vibe-trading}"
PAKET="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR_INSTAL" || { echo "Belum terpasang di $DIR_INSTAL"; exit 1; }
DC="docker compose -f docker-compose.yml -f docker-compose.kantor.yml"

if [ "${1:-}" = "log" ]; then $DC logs --tail 80 vibe-trading; exit 0; fi

echo "== Status container"; $DC ps vibe-trading
echo; echo "== Health"; curl -sS -m 5 http://127.0.0.1:8899/health || echo "TIDAK MERESPONS"
echo

export VT_URL=http://127.0.0.1:8899
export VT_KEY="$(grep -E '^API_AUTH_KEY=' agent/.env | tail -1 | cut -d= -f2-)"
echo "== Tes peran 'rutin' (DeepSeek V4 Flash)"
python3 "$PAKET/contoh_integrasi.py" rutin "Jawab singkat dalam bahasa Indonesia: sebutkan model AI yang sedang kamu pakai, lalu harga BTC-USDT terakhir." | tail -n 15
echo
echo "== Tes peran 'analis' (DeepSeek V4 Pro)"
python3 "$PAKET/contoh_integrasi.py" analis "Jawab singkat dalam bahasa Indonesia: sebutkan model AI yang sedang kamu pakai." | tail -n 15
