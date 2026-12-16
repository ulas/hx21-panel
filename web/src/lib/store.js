import { t as $t } from './i18n';
// Uygulama durumu: yetenekler (caps), bildirimler, onay bekleyen değişiklik.
import { reactive } from 'vue';
import { hx, rpc } from './api';
import { setUi } from './ui';

export const app = reactive({
  caps: null,
  name: { hostname: localStorage.getItem('hx21.host') || '' }, // logo alanı
  toasts: [],
  rollback: { pending: false, seconds: 0, newIp: null, open: false },
  confirm: null, // { title, text, okText, danger, typed, resolve }
});

let tid = 0;
export function toast(text, kind = 'ok', ms = 3500) {
  const id = ++tid;
  app.toasts.push({ id, text, kind });
  setTimeout(() => { app.toasts = app.toasts.filter((t) => t.id !== id); }, ms);
}
export const toastErr = (e) => toast(e?.message || String(e), 'err', 6000);

export function setName(hostname) {
  if (hostname) { app.name.hostname = hostname; localStorage.setItem('hx21.host', hostname); }
  if (app.caps && hostname) app.caps.hostname = hostname;
}

// Oturum açmadan cihaz adını al (giriş ekranı)
export async function loadName() {
  try { const r = await rpc('hx21', 'name', {}, { sid: '00000000000000000000000000000000', timeout: 4000 }); setName(r.hostname); setUi(r.ui); }
  catch { /* eski backend: sessizce geç */ }
}

export async function loadCaps() {
  app.caps = await hx('caps');
  setName(app.caps.hostname);
  setUi(app.caps.ui);
  if (app.caps.rollback?.pending) openRollback(app.caps.rollback.seconds, null);
  return app.caps;
}

export function openRollback(seconds, newIp) {
  Object.assign(app.rollback, { pending: true, seconds, newIp, open: true });
}

// Promise tabanlı onay penceresi
export function ask(opts) {
  return new Promise((resolve) => { app.confirm = { okText: $t('Onayla'), ...opts, resolve }; });
}

// Kaydet sonrası ortak akış: rollback dönerse pencereyi aç
export function afterApply(res, msg = $t('Kaydedildi, uygulanıyor…')) {
  if (res?.pending) openRollback(res.seconds, res.new_ip || null);
  else toast(msg);
}
