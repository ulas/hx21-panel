// Ortak örnekleyici: grafik sayfalarından biri açılınca başlar, oturum boyunca 2 sn'de bir
// trafik ve sistem örneği toplar (sekme gizliyken durur). Böylece sayfa değiştirince geçmiş
// kaybolmaz; grafikler 1 saate kadar geriye gösterebilir.
import { reactive } from 'vue';
import { hx, session } from './api';

export const MAX_SEC = 3600;
const STEP = 2000;

export const S = reactive({
  tick: 0,             // her yeni örnekte artar (grafikler buna bakar)
  t: [],               // zaman damgaları (sn)
  net: {},             // dev → { rx: [], tx: [] }  (bayt/sn)
  named: [],           // [{ key, label, dev, sub }]
  totals: {},          // dev → { rx, tx } (toplam bayt)
  sys: { load1: [], load5: [], load15: [], cpu: [], mem: [], ct: [] },
  last: null,          // son rt_system yanıtı
  wifi: {},            // ifname → { t: [], sig: [], noise: [], rate: [] }
  wifiOn: false,       // yalnız kablosuz grafiği açıkken sorgula
  error: '',
});

let timer = null, prevNet = null, prevCpu = null, running = false;

function trim(arr, n) { if (arr.length > n) arr.splice(0, arr.length - n); }
const N = MAX_SEC / (STEP / 1000);

async function sample() {
  if (running) return;
  running = true;
  try {
    const [tr, sys] = await Promise.all([hx('traffic'), hx('rt_system')]);
    S.error = '';
    const now = tr.time;
    S.named = tr.named || [];
    if (prevNet) {
      const dt = Math.max(1, now - prevNet.time);
      S.t.push(now);
      for (const [dev, st] of Object.entries(tr.devices)) {
        const p = prevNet.devices[dev];
        const h = (S.net[dev] ||= { rx: new Array(S.t.length - 1).fill(null), tx: new Array(S.t.length - 1).fill(null) });
        h.rx.push(st && p ? Math.max(0, (st.rx - p.rx) / dt) : null);
        h.tx.push(st && p ? Math.max(0, (st.tx - p.tx) / dt) : null);
      }
      // kaybolan cihazlar için boşluk
      for (const [dev, h] of Object.entries(S.net)) while (h.rx.length < S.t.length) { h.rx.push(null); h.tx.push(null); }
      const c = sys.cpu;
      const cpu = prevCpu && c.total > prevCpu.total ? 100 - ((c.idle - prevCpu.idle) / (c.total - prevCpu.total)) * 100 : null;
      S.sys.load1.push(sys.load[0]); S.sys.load5.push(sys.load[1]); S.sys.load15.push(sys.load[2]);
      S.sys.cpu.push(cpu);
      S.sys.mem.push(sys.mem.total ? ((sys.mem.total - sys.mem.available) / sys.mem.total) * 100 : null);
      S.sys.ct.push(sys.conntrack.count);
      trim(S.t, N);
      for (const h of Object.values(S.net)) { trim(h.rx, N); trim(h.tx, N); }
      for (const a of Object.values(S.sys)) trim(a, N);
    }
    for (const [dev, st] of Object.entries(tr.devices)) if (st) S.totals[dev] = st;
    prevNet = tr; prevCpu = sys.cpu; S.last = sys;
    if (S.wifiOn) {
      const w = await hx('rt_wireless', {}, { timeout: 10000 });
      for (const i of w.ifaces) {
        const h = (S.wifi[i.ifname] ||= { t: [], sig: [], noise: [], rate: [], info: i });
        h.info = i;
        h.t.push(w.time); h.sig.push(i.signal ?? null); h.noise.push(i.noise ?? null); h.rate.push(i.bitrate ? i.bitrate / 1000 : null);
        for (const k of ['t', 'sig', 'noise', 'rate']) trim(h[k], N);
      }
    }
    S.tick++;
  } catch (e) { S.error = e.message; }
  finally { running = false; }
}

function loop() {
  clearTimeout(timer);
  if (!session.active) { timer = null; return; }
  if (!document.hidden) sample();
  timer = setTimeout(loop, STEP);
}

let listening = false;
export function startSampler() {
  if (!listening) { listening = true; document.addEventListener('visibilitychange', () => { if (!document.hidden && session.active && timer) loop(); }); }
  if (timer) return;
  loop();
}
export function resetSampler() {
  clearTimeout(timer); timer = null; prevNet = null; prevCpu = null;
  S.t = []; S.net = {}; S.totals = {}; S.wifi = {}; S.named = []; S.last = null;
  for (const k of Object.keys(S.sys)) S.sys[k] = [];
}
