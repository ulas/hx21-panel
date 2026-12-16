import { t as $t } from './i18n';
import { onMounted, onUnmounted, reactive, ref } from 'vue';

// ── biçimlendirme ──
export function bytes(n, dec = 1) {
  if (n == null || isNaN(n)) return '—';
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  let i = 0;
  n = Number(n);
  while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
  return `${n.toFixed(i === 0 ? 0 : dec)} ${u[i]}`;
}

export function rate(bps) {
  if (bps == null || isNaN(bps)) return '—';
  const bits = bps * 8;
  if (bits >= 1e9) return `${(bits / 1e9).toFixed(2)} Gbit/s`;
  if (bits >= 1e6) return `${(bits / 1e6).toFixed(1)} Mbit/s`;
  if (bits >= 1e3) return `${(bits / 1e3).toFixed(0)} kbit/s`;
  return `${bits.toFixed(0)} bit/s`;
}

export function duration(s) {
  if (s == null) return '—';
  s = Math.floor(s);
  const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
  if (d) return $t('{0} g {1} sa', d, h);
  if (h) return $t('{0} sa {1} dk', h, m);
  if (m) return $t('{0} dk {1} sn', m, s % 60);
  return `${s} sn`;
}

export const pct = (a, b) => (b ? Math.round((a / b) * 100) : 0);

export const bandLabel = (b) => ({ '2g': $t('2,4 GHz'), '5g': '5 GHz', '6g': '6 GHz', '60g': '60 GHz' }[b] || b || '—');

export function signalLevel(dbm) {
  if (dbm == null) return 0;
  if (dbm >= -55) return 4;
  if (dbm >= -65) return 3;
  if (dbm >= -75) return 2;
  return 1;
}

// ── düzenli sorgulama: sekme gizliyken durur (router CPU'su boşa yorulmaz) ──
export function usePoll(fn, ms) {
  let timer = null, stopped = false, running = false;
  async function tick() {
    clearTimeout(timer);
    if (stopped) return;
    if (!document.hidden && !running) {
      running = true;
      try { await fn(); } catch { /* sayfa kendi hatasını gösterir */ }
      running = false;
    }
    if (!stopped) timer = setTimeout(tick, ms);
  }
  const onVis = () => { if (!document.hidden) tick(); };
  onMounted(() => { tick(); document.addEventListener('visibilitychange', onVis); });
  onUnmounted(() => { stopped = true; clearTimeout(timer); document.removeEventListener('visibilitychange', onVis); });
  return { refresh: tick };
}

// ── async işlem durumu ──
export function useTask() {
  const st = reactive({ busy: false, error: '' });
  async function run(fn) {
    st.busy = true; st.error = '';
    try { return await fn(); }
    catch (e) { st.error = e.message || String(e); throw e; }
    finally { st.busy = false; }
  }
  return { st, run };
}

// Sayfa verisini yükle: {data, loading, error, reload}
export function useLoad(fn) {
  const data = ref(null), loading = ref(true), error = ref('');
  async function reload() {
    loading.value = true; error.value = '';
    try { data.value = await fn(); }
    catch (e) { error.value = e.message; }
    finally { loading.value = false; }
  }
  onMounted(reload);
  return { data, loading, error, reload };
}

export const clone = (o) => JSON.parse(JSON.stringify(o));
