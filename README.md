# Kantor Virtual Trading — Installer Vibe-Trading

**Pasang di VPS Ubuntu dengan satu baris** (tempel di terminal VPS, lalu masukkan API key DeepSeek saat diminta):

```bash
curl -fsSL https://raw.githubusercontent.com/Hery1985/vibe-trading-kantor/main/pasang-kantor.sh -o pasang.sh && sudo bash pasang.sh
```

Repository ini tidak berisi API key apa pun. API key hanya diketik langsung di VPS.

---

Isi paket ini memasang **Vibe-Trading** (AI agent riset & backtest trading) di VPS. Cukup **API key DeepSeek**:

| Peran | Model | Dipakai untuk |
|---|---|---|
| **analis** | DeepSeek V4 Pro | Backtest, menulis & menilai strategi, alasan sinyal |
| **rutin** | DeepSeek V4 Flash | Ringkasan pasar, laporan pagi, cek coin favorit |

Kalau nanti punya API key Claude, peran **analis** bisa dipindah ke Claude Sonnet 5.5 (lihat bagian "Menambah Claude nanti").

Trading riil **mati**: tidak ada koneksi broker, agent hanya meneliti dan memberi sinyal. Order tetap Bapak yang eksekusi.

---

## Yang perlu disiapkan

1. **VPS Ubuntu** (22.04/24.04), RAM minimal **4 GB**, disk kosong ±15 GB, akses `sudo`.
2. **API key DeepSeek**: buka platform.deepseek.com, masuk menu *API keys*, klik *Create new API key*, lalu salin. Pastikan saldo sudah terisi.
3. *(Opsional)* **Bot Telegram baru** dari @BotFather, dan ID Telegram Bapak (cek di @userinfobot).

> API key itu seperti PIN ATM. Jangan dikirim lewat chat, email, atau grup. Cukup ditempel di VPS saat diminta.

---

## Langkah pemasangan (cukup 1 file)

### 1. Upload `pasang-kantor.sh` ke VPS
Pakai menu upload file di panel VPS (misalnya Hostinger) atau dari komputer:
```bash
scp pasang-kantor.sh user@IP_VPS:~/
```

### 2. Jalankan
Buka terminal VPS (bisa dari "Browser terminal" di panel Hostinger), lalu ketik:
```bash
sudo bash pasang-kantor.sh
```

### 3. Tempel API key saat diminta
Muncul tulisan **API key DeepSeek:**. Tempel key-nya lalu tekan **Enter**. Teks memang tidak terlihat saat ditempel, itu normal. Pertanyaan API key Claude cukup dilewati dengan **Enter**.

### 4. Tunggu selesai
Pertama kali butuh **10–20 menit**. Di akhir muncul **API_AUTH_KEY**. Simpan kunci ini, karena web app kantor virtual memakainya untuk memanggil Vibe-Trading.

### 5. Tes
```bash
sudo bash /opt/vibe-trading-kantor/cek.sh
```
Kalau berhasil, kedua peran menjawab dan menyebut model yang dipakai. Kalau ada error, jalankan `sudo bash /opt/vibe-trading-kantor/cek.sh log` dan kirim **pesan error-nya saja** (tanpa API key) ke Claude.

---

## Membuka tampilan Web (dari laptop)

Demi keamanan, Vibe-Trading hanya bisa diakses dari dalam VPS. Untuk membukanya dari laptop, buat "terowongan" SSH:
```bash
ssh -L 8899:127.0.0.1:8899 user@IP_VPS
```
Biarkan jendela itu terbuka, lalu buka browser ke **http://localhost:8899**. Saat diminta, masukkan API_AUTH_KEY di menu Settings.

Di Web UI Bapak bisa chat dengan agent, melihat hasil backtest (Run Detail), simulasi trading (`/paper-trading`), dan mengatur laporan terjadwal (`/scheduled`).

---

## Menyambungkan ke web app kantor virtual

Ada dua contoh kode siap pakai di folder `/opt/vibe-trading-kantor`. Keduanya tidak butuh instalasi tambahan.

- `contoh_integrasi.py` — untuk backend Python
- `contoh_integrasi.js` — untuk backend Node.js (v18+)

Cara kerja: buat sesi dengan memilih peran (`analis`/`rutin`), kirim pertanyaan, tunggu sampai selesai, lalu ambil jawabannya.

```bash
export VT_URL=http://127.0.0.1:8899
export VT_KEY=isi_API_AUTH_KEY
python3 contoh_integrasi.py analis "Backtest MA 20/50 di BTC-USDT tahun 2025 timeframe harian, bandingkan dengan beli-tahan, laporkan max drawdown"
python3 contoh_integrasi.py rutin  "Ringkas kondisi BTC, ETH, SOL hari ini dalam 5 poin"
```

Di kode Node.js:
```js
const { tanyaVibe } = require('./contoh_integrasi.js');
const hasil = await tanyaVibe('rutin', 'Ringkas kondisi BTC hari ini');
console.log(hasil.jawaban);
```

Catatan:
- Kalau web app **satu VPS** dengan Vibe-Trading, pakai `VT_URL=http://127.0.0.1:8899`.
- Kalau web app di **server lain**, jangan buka port 8899 ke internet begitu saja. Pasang reverse proxy HTTPS (Nginx/Caddy) dan tetap pakai API_AUTH_KEY.
- Backtest bisa makan waktu beberapa menit. Jalankan di belakang layar dan tampilkan status "sedang dianalisis" di dashboard.

---

## (Opsional) Sinyal & laporan ke Telegram

```bash
sudo bash /opt/vibe-trading-kantor/pasang_telegram.sh <TOKEN_BOT> <ID_TELEGRAM>
```
Gunakan bot **baru**, jangan token Wingman atau bot lain yang sedang jalan, karena satu token hanya boleh dipakai satu program. Setelah itu Bapak bisa chat langsung dengan agent lewat Telegram, dan laporan terjadwal dari Web UI (`/scheduled`) bisa dikirim ke sana.

Catatan: chat lewat Telegram dan Web UI memakai model bawaan, yaitu DeepSeek V4 Pro.

---

## Perintah sehari-hari

| Keperluan | Perintah (di VPS) |
|---|---|
| Cek kesehatan + tes model | `sudo bash /opt/vibe-trading-kantor/cek.sh` |
| Lihat log | `sudo bash /opt/vibe-trading-kantor/cek.sh log` |
| Hentikan | `cd /opt/vibe-trading && sudo docker compose -f docker-compose.yml -f docker-compose.kantor.yml stop` |
| Nyalakan lagi | `cd /opt/vibe-trading && sudo docker compose -f docker-compose.yml -f docker-compose.kantor.yml up -d vibe-trading` |
| Ganti API key | edit `/opt/vibe-trading/agent/.env`, lalu "Nyalakan lagi" di atas |

Riwayat chat, hasil backtest, dan memori agent tersimpan di volume Docker, jadi tidak hilang saat restart.

---

## Mengatur biaya

- DeepSeek memakai sistem saldo (top up). Isi secukupnya dulu supaya pengeluaran terkendali.
- Tugas yang sering dan ringan pakai peran **rutin** (V4 Flash, lebih murah). Peran **analis** (V4 Pro) untuk backtest dan analisis penting.
- Pantau pemakaian di dashboard masing-masing pada minggu pertama, lalu sesuaikan.

## Menambah Claude nanti

1. Isi `ANTHROPIC_API_KEY=` di `/opt/vibe-trading/agent/.env`, lalu nyalakan ulang (lihat tabel perintah).
2. Di `contoh_integrasi.py` / `.js`, ganti baris peran `analis` dengan baris Claude yang sudah disiapkan dalam komentar tepat di bawahnya.

## Penting

Vibe-Trading adalah alat riset. Hasil backtest tidak menjamin hasil di masa depan, dan sinyal agent bukan saran investasi. Fitur trading riil Vibe-Trading masih eksperimental. Biarkan tetap mati.
