#!/usr/bin/env bash
# =====================================================================
#  Buka tampilan web Vibe-Trading lewat internet (HTTPS + login).
#  Pakai (di VPS):  sudo bash buka-web.sh            -> alamat bawaan Hostinger
#                   sudo bash buka-web.sh trading.domainanda.com
# =====================================================================
set -euo pipefail
hijau() { printf '\033[32m%s\033[0m\n' "$*"; }
kuning() { printf '\033[33m%s\033[0m\n' "$*"; }
merah() { printf '\033[31m%s\033[0m\n' "$*"; }

[ "$(id -u)" -eq 0 ] || { merah "Jalankan dengan sudo:  sudo bash $0"; exit 1; }
docker network inspect vibe-trading_default >/dev/null 2>&1 || {
  merah "Vibe-Trading belum terpasang/berjalan. Jalankan installer dulu."; exit 1; }

ALAMAT="${1:-$(hostname -s).hstgr.cloud}"
echo
hijau "Alamat web: https://$ALAMAT"
echo

read -rp "Buat username login web (contoh: hery): " U </dev/tty
U="${U//[^A-Za-z0-9_.-]/}"
[ -n "$U" ] || { merah "Username kosong."; exit 1; }
while true; do
  read -rsp "Buat password login web (minimal 10 karakter, tidak terlihat saat diketik): " P </dev/tty; echo
  read -rsp "Ketik ulang password: " P2 </dev/tty; echo
  if [ "${#P}" -lt 10 ]; then kuning "Terlalu pendek, coba lagi."; continue; fi
  if [ "$P" != "$P2" ]; then kuning "Tidak sama, coba lagi."; continue; fi
  break
done

# Beri tahu Vibe-Trading bahwa ada penjaga pintu HTTPS di depannya
# (tanpa ini, permintaan dari browser lewat HTTPS ditolak 403).
ENV_FILE=/opt/vibe-trading/agent/.env
if ! grep -q '^FORWARDED_ALLOW_IPS=' "$ENV_FILE"; then
  printf '\n# Penjaga pintu HTTPS (Caddy) di jaringan Docker\nFORWARDED_ALLOW_IPS=172.16.0.0/12,127.0.0.1\n' >> "$ENV_FILE"
  (cd /opt/vibe-trading && docker compose -f docker-compose.yml -f docker-compose.kantor.yml up -d --force-recreate vibe-trading >/dev/null)
fi
# Pengunjung lewat IPv6 (umumnya HP/4G) terlihat datang dari gateway Docker;
# izinkan nama alamat web ini supaya tidak ditolak "Untrusted local API host".
# API key tetap wajib untuk semua permintaan.
if ! grep -q "^API_ALLOWED_HOSTS=.*$ALAMAT" "$ENV_FILE"; then
  printf 'API_ALLOWED_HOSTS=%s\n' "$ALAMAT" >> "$ENV_FILE"
  (cd /opt/vibe-trading && docker compose -f docker-compose.yml -f docker-compose.kantor.yml up -d --force-recreate vibe-trading >/dev/null)
fi

hijau "Menyiapkan pengaman HTTPS + login ..."
HASH=$(docker run --rm caddy:2 caddy hash-password --plaintext "$P")
unset P P2
mkdir -p /opt/vibe-web
# Login web untuk halaman utama. File tampilan publik (/assets) dan permintaan
# yang membawa kunci Vibe-Trading (Bearer / tiket SSE) tidak dimintai login.
# Permintaan data dari web membawa API_AUTH_KEY sendiri dan diperiksa oleh Vibe-Trading.
cat > /opt/vibe-web/Caddyfile.baru <<'CADDY'
__ALAMAT__ {
	@perlu_login {
		not header Authorization "Bearer *"
		not path /assets/* /favicon* /*.png /*.svg /*.ico /*.webmanifest
		not query ticket=*
	}
	@basic_lewat header Authorization "Basic *"
	route {
		basic_auth @perlu_login {
			__USER__ __HASH__
		}
		request_header @basic_lewat -Authorization
		reverse_proxy vibe-trading:8899 {
			flush_interval -1
		}
	}
}
CADDY
python3 - "$ALAMAT" "$U" "$HASH" <<'PY'
import sys
p = "/opt/vibe-web/Caddyfile.baru"
s = open(p).read()
s = s.replace("__ALAMAT__", sys.argv[1]).replace("__USER__", sys.argv[2]).replace("__HASH__", sys.argv[3])
open(p, "w").write(s)
PY
if ! docker run --rm -v /opt/vibe-web/Caddyfile.baru:/etc/caddy/Caddyfile:ro caddy:2 \
     caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile >/tmp/caddy-validate.log 2>&1; then
  merah "Konfigurasi web tidak valid, tidak diganti. Kirim isi log ini ke Claude:"
  tail -n 15 /tmp/caddy-validate.log
  exit 1
fi
mv /opt/vibe-web/Caddyfile.baru /opt/vibe-web/Caddyfile
chmod 644 /opt/vibe-web/Caddyfile

# Buka port web di firewall Ubuntu kalau aktif.
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
  ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null
fi

docker rm -f vibe-web >/dev/null 2>&1 || true
docker run -d --name vibe-web --restart unless-stopped \
  --network vibe-trading_default \
  -p 80:80 -p 443:443 \
  -v /opt/vibe-web/Caddyfile:/etc/caddy/Caddyfile:ro \
  -v vibe-web-data:/data -v vibe-web-config:/config \
  caddy:2 >/dev/null

hijau "Menunggu sertifikat HTTPS (biasanya < 1 menit) ..."
for _ in $(seq 1 24); do
  if curl -s -o /dev/null -w '%{http_code}' -m 5 "https://$ALAMAT/" 2>/dev/null | grep -q '401'; then
    echo
    hijau "SELESAI. Buka di browser (laptop atau HP):"
    echo "   https://$ALAMAT"
    echo "   Login dengan username '$U' dan password yang baru dibuat."
    exit 0
  fi
  sleep 5
done
kuning "Server web sudah jalan, tapi HTTPS belum terverifikasi dari dalam VPS."
echo "Coba buka https://$ALAMAT di browser. Kalau gagal, kirim hasil perintah ini:"
echo "   docker logs --tail 40 vibe-web"
