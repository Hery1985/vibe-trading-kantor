// Contoh integrasi Node.js (v18+, tanpa npm install) untuk web app / bot kantor virtual.
//
//   VT_URL=http://127.0.0.1:8899 VT_KEY=isi_API_AUTH_KEY node contoh_integrasi.js analis "Backtest MA 20/50 BTC-USDT 2025"
//
// Di kode sendiri:  const { tanyaVibe } = require('./contoh_integrasi.js');
//                   const hasil = await tanyaVibe('rutin', 'Ringkas kondisi BTC hari ini');

const VT_URL = (process.env.VT_URL || 'http://127.0.0.1:8899').replace(/\/$/, '');
const VT_KEY = process.env.VT_KEY || '';
const BATAS_TUNGGU_MS = 15 * 60 * 1000;

const MODEL_PER_PERAN = {
  analis: { provider: 'deepseek', model: 'deepseek-v4-pro' },
  // Kalau nanti punya API key Claude, ganti baris "analis" di atas menjadi:
  // analis: { provider: 'anthropic', model: 'claude-sonnet-5-5', reasoning_effort: 'medium' },
  rutin: { provider: 'deepseek', model: 'deepseek-v4-flash' },
};
const SELESAI = new Set(['run.completed', 'run.failed', 'run.cancelled',
  'attempt.completed', 'attempt.failed', 'attempt.cancelled']);

function header(json = true) {
  const h = {};
  if (json) h['Content-Type'] = 'application/json';
  if (VT_KEY) h.Authorization = `Bearer ${VT_KEY}`;
  return h;
}

async function panggil(method, path, body) {
  const res = await fetch(VT_URL + path, {
    method, headers: header(), body: body === undefined ? undefined : JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`Error ${res.status} dari Vibe-Trading: ${await res.text()}`);
  return res.json();
}

async function tungguSelesai(sid, siap) {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), BATAS_TUNGGU_MS);
  try {
    const res = await fetch(`${VT_URL}/sessions/${sid}/events`, { headers: header(false), signal: ctrl.signal });
    siap();
    const dekoder = new TextDecoder();
    let sisa = '';
    let event = null;
    for await (const potongan of res.body) {
      sisa += dekoder.decode(potongan, { stream: true });
      const baris = sisa.split('\n');
      sisa = baris.pop();
      for (const b of baris) {
        if (b.startsWith('event:')) event = b.slice(6).trim();
        else if (b.startsWith('data:') && SELESAI.has(event)) {
          const data = JSON.parse(b.slice(5).trim() || '{}');
          if (event.endsWith('.completed')) return { status: 'completed', info: data.summary };
          return { status: 'failed', info: data.error || data.summary || event };
        }
      }
    }
    return { status: 'failed', info: 'aliran event berhenti' };
  } catch (e) {
    siap();
    return { status: ctrl.signal.aborted ? 'timeout' : 'failed', info: String(e) };
  } finally {
    clearTimeout(timer);
  }
}

async function tanyaVibe(peran, pertanyaan) {
  if (!MODEL_PER_PERAN[peran]) throw new Error(`Peran tidak dikenal: ${peran}`);
  const sesi = await panggil('POST', '/sessions', {
    title: `[${peran}] ${pertanyaan.slice(0, 60)}`,
    config: { model_selection: MODEL_PER_PERAN[peran] },
  });
  const sid = sesi.session_id;
  // Buka aliran event dulu, baru kirim pertanyaan.
  let siap;
  const terbuka = new Promise((r) => { siap = r; });
  const tunggu = tungguSelesai(sid, siap);
  await terbuka;
  await panggil('POST', `/sessions/${sid}/messages`, { content: pertanyaan });
  const { status, info } = await tunggu;
  if (status !== 'completed') return { sesi: sid, status, jawaban: `GAGAL: ${info}` };
  const pesan = await panggil('GET', `/sessions/${sid}/messages?limit=200`);
  const jawaban = pesan.filter((m) => m.role === 'assistant').map((m) => m.content);
  return { sesi: sid, status, jawaban: jawaban.at(-1) || info || '(Selesai tanpa teks jawaban.)' };
}

module.exports = { tanyaVibe, MODEL_PER_PERAN };

if (require.main === module) {
  const [peran, ...kata] = process.argv.slice(2);
  if (!MODEL_PER_PERAN[peran] || kata.length === 0) {
    console.log('Pakai: node contoh_integrasi.js <analis|rutin> "pertanyaan"');
    process.exit(1);
  }
  tanyaVibe(peran, kata.join(' '))
    .then((h) => { console.log(`Sesi: ${h.sesi}\n\n${h.jawaban}`); })
    .catch((e) => { console.error(e.message); process.exit(1); });
}
