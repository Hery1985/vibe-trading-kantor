#!/usr/bin/env bash
# =====================================================================
#  Pasang Vibe-Trading untuk Kantor Virtual Trading (Ubuntu/Debian VPS)
#  Pakai:  sudo bash setup.sh
#  Aman dijalankan berulang kali (setelah mengisi API key, jalankan lagi).
# =====================================================================
set -euo pipefail

DIR_INSTAL="${DIR_INSTAL:-/opt/vibe-trading}"
REPO="https://github.com/HKUDS/Vibe-Trading.git"
# Versi yang sudah diuji. Ganti ke "main" kalau ingin versi terbaru.
VT_COMMIT="${VT_COMMIT:-0b039db0a7fe94b053358996674e3640c35d890f}"
PAKET="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

hijau() { printf '\033[32m%s\033[0m\n' "$*"; }
kuning() { printf '\033[33m%s\033[0m\n' "$*"; }
merah() { printf '\033[31m%s\033[0m\n' "$*"; }

if [ "$(id -u)" -ne 0 ]; then
  merah "Jalankan dengan sudo:  sudo bash setup.sh"; exit 1
fi

# ---------- 0. Tunggu update otomatis Ubuntu selesai ----------
# Semua perintah apt (termasuk installer Docker) menunggu antrean paket
# hingga 20 menit, bukan langsung gagal.
echo 'DPkg::Lock::Timeout "1200";' > /etc/apt/apt.conf.d/99tunggu-kunci
apt_sibuk() {
  pgrep -x apt-get >/dev/null 2>&1 || pgrep -x dpkg >/dev/null 2>&1 || \
  pgrep -f '^/usr/bin/python3 /usr/bin/unattended-upgrade' >/dev/null 2>&1
}
if apt_sibuk; then
  kuning "Ubuntu sedang menjalankan update otomatis. Menunggu sampai selesai (bisa beberapa menit)..."
  for _ in $(seq 1 90); do apt_sibuk || break; sleep 10; done
  hijau "Lanjut."
fi
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

# ---------- 1. Docker ----------
if ! command -v docker >/dev/null 2>&1; then
  kuning "[1/6] Docker belum ada, memasang Docker..."
  apt-get update -y && apt-get install -y curl git openssl
  curl -fsSL https://get.docker.com | sh
else
  hijau "[1/6] Docker sudah terpasang."
fi
command -v git >/dev/null 2>&1 || apt-get install -y git
command -v openssl >/dev/null 2>&1 || apt-get install -y openssl
docker compose version >/dev/null 2>&1 || { merah "Plugin 'docker compose' tidak ada. Pasang docker-compose-plugin."; exit 1; }

RAM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
if [ "$RAM_MB" -lt 3500 ]; then
  kuning "Peringatan: RAM VPS hanya ${RAM_MB} MB. Disarankan minimal 4 GB."
fi

# ---------- 2. Ambil kode Vibe-Trading ----------
if [ ! -d "$DIR_INSTAL/.git" ]; then
  hijau "[2/6] Mengunduh Vibe-Trading ke $DIR_INSTAL ..."
  git clone "$REPO" "$DIR_INSTAL"
else
  hijau "[2/6] Kode sudah ada, memperbarui ..."
  git -C "$DIR_INSTAL" fetch --quiet origin
fi
git -C "$DIR_INSTAL" -c advice.detachedHead=false checkout --quiet "$VT_COMMIT"

# ---------- 3. Salin file kantor ----------
hijau "[3/6] Menyalin file konfigurasi kantor ..."
cp "$PAKET/Dockerfile.kantor" "$PAKET/docker-compose.kantor.yml" "$DIR_INSTAL/"
ENV_FILE="$DIR_INSTAL/agent/.env"
if [ ! -f "$ENV_FILE" ]; then
  cp "$PAKET/kantor.env" "$ENV_FILE"
  KUNCI=$(openssl rand -hex 24)
  sed -i "s/^API_AUTH_KEY=.*/API_AUTH_KEY=$KUNCI/" "$ENV_FILE"
  hijau "      File $ENV_FILE dibuat, API_AUTH_KEY diisi otomatis."
fi
chmod 600 "$ENV_FILE"

# ---------- 4. Cek API key ----------
ambil() { grep -E "^$1=" "$ENV_FILE" | tail -1 | cut -d= -f2- | tr -d '[:space:]'; }
isi_key() {  # isi_key NAMA_VARIABEL NILAI
  local nilai="${2//[[:space:]]/}"
  [ -z "$nilai" ] && return 0
  nilai="${nilai//[^A-Za-z0-9_.-]/}"
  sed -i "s|^$1=.*|$1=$nilai|" "$ENV_FILE"
}
# Tanya API key langsung kalau belum diisi (input tidak terlihat di layar).
if [ -z "$(ambil DEEPSEEK_API_KEY)" ] && [ -r /dev/tty ]; then
  echo
  kuning "Tempel API key DeepSeek (dari platform.deepseek.com -> API keys), lalu tekan Enter."
  kuning "Teks tidak akan terlihat saat ditempel, itu normal."
  read -rsp "API key DeepSeek: " KEY_DS </dev/tty; echo
  isi_key DEEPSEEK_API_KEY "$KEY_DS"
  if [ -z "$(ambil ANTHROPIC_API_KEY)" ]; then
    read -rsp "API key Claude (opsional, tekan Enter saja untuk lewati): " KEY_CL </dev/tty; echo
    isi_key ANTHROPIC_API_KEY "$KEY_CL"
  fi
  unset KEY_DS KEY_CL
fi
if [ -z "$(ambil DEEPSEEK_API_KEY)" ]; then
  echo
  kuning "[4/6] API key DeepSeek belum diisi. Langkah berikutnya:"
  echo "   1) Buka file:   sudo nano $ENV_FILE"
  echo "   2) Isi baris DEEPSEEK_API_KEY=   (ANTHROPIC_API_KEY boleh dikosongkan)"
  echo "   3) Simpan (Ctrl+O, Enter, Ctrl+X), lalu jalankan lagi:  sudo bash $PAKET/setup.sh"
  exit 0
fi
if [ -n "$(ambil ANTHROPIC_API_KEY)" ]; then
  hijau "[4/6] API key DeepSeek & Claude sudah diisi."
else
  hijau "[4/6] API key DeepSeek sudah diisi (Claude belum dipakai, tidak apa-apa)."
fi

# ---------- 5. Build & jalankan ----------
hijau "[5/6] Membangun image (pertama kali bisa 10-20 menit) ..."
cd "$DIR_INSTAL"
docker build -t vibe-trading:dasar .
docker compose -f docker-compose.yml -f docker-compose.kantor.yml build vibe-trading
# File .env dipasang ke dalam container dan dibaca oleh user "vibe" (bukan root).
UID_VIBE=$(docker run --rm --entrypoint id vibe-trading:kantor -u)
chown "$UID_VIBE" "$ENV_FILE" && chmod 600 "$ENV_FILE"
docker compose -f docker-compose.yml -f docker-compose.kantor.yml up -d vibe-trading

# ---------- 6. Tunggu sampai siap ----------
hijau "[6/6] Menunggu server siap ..."
for _ in $(seq 1 60); do
  if curl -fsS -m 3 http://127.0.0.1:8899/health >/dev/null 2>&1; then
    echo
    hijau "SELESAI. Vibe-Trading berjalan di http://127.0.0.1:8899 (hanya dari dalam VPS)."
    echo "API_AUTH_KEY untuk web app kantor virtual:"
    echo "   $(ambil API_AUTH_KEY)"
    echo
    echo "Tes cepat:   bash $PAKET/cek.sh"
    exit 0
  fi
  sleep 5
done
merah "Server belum merespons setelah 5 menit. Lihat log:"
echo "   cd $DIR_INSTAL && docker compose logs --tail 80 vibe-trading"
exit 1
