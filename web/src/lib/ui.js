import { t as $t } from './i18n';
// Tema ve dil: router'da (/etc/config/hx21 → ui) saklanır. İlk boyamada titreme olmasın
// diye son bilinen değer tarayıcıda da tutulur; router'dan gelen değer her zaman kazanır.
import { reactive } from 'vue';
import { LANG } from './i18n';

const cache = (() => { try { return JSON.parse(localStorage.getItem('hx21.ui') || '{}'); } catch { return {}; } })();
export const ui = reactive({ theme: cache.theme || 'tailadmin', lang: cache.lang || 'en', layout: cache.layout || 'gl', range: cache.range || 300, applied: 'tailadmin' });

const mq = window.matchMedia ? window.matchMedia('(prefers-color-scheme: dark)') : null;
// GL.iNet temaları firmware'deki sırayla ve adlarla (theme_list: default, classic, dark → Default / Classic / Dark)
// sol menü (GL.iNet), üst menü (Brovi), ASUS (üst şerit + sol menü + sekmeler)
export const LAYOUTS = [['gl', $t('Sol menü (GL.iNet)')], ['top', $t('Üst menü (Brovi)')], ['asus', 'ASUS']];
export const THEMES = [['tailadmin', $t('TailAdmin Açık')], ['tailadmin-dark', $t('TailAdmin Koyu')], ['default', $t('Varsayılan')], ['classic', $t('Klasik')], ['dark', $t('Koyu')], ['auto', $t('Sistemle aynı')]];
export const LANGS = [['tr', 'Türkçe'], ['en', 'English']];

export function applyTheme() {
  const t = ui.theme === 'auto' ? (mq?.matches ? 'dark' : 'default') : ui.theme;
  ui.applied = t;
  document.documentElement.dataset.theme = t;
  document.documentElement.lang = ui.lang;
}
mq?.addEventListener?.('change', () => { if (ui.theme === 'auto') applyTheme(); });

// Router'dan gelen değeri uygula. Dil değiştiyse sayfa yeniden yüklenir
// (sabit metinler modül yüklenirken çevrilir).
export function setUi(v, { reloadOnLang = true } = {}) {
  if (!v) return;
  const langChanged = v.lang && v.lang !== ui.lang;
  if (v.theme) ui.theme = v.theme;
  if (v.lang) ui.lang = v.lang;
  if (v.layout) ui.layout = v.layout;
  if (v.range) ui.range = Number(v.range);
  try { localStorage.setItem('hx21.ui', JSON.stringify({ theme: ui.theme, lang: ui.lang, layout: ui.layout, range: ui.range })); } catch { /* */ }
  applyTheme();
  // dil değişince yeniden yükle; tarayıcı depolamayı engellese de doğru dille açılsın ve döngüye girmesin diye dil bir kez
  // adreste taşınır (?lang=); açılışta okunup adresten silinir (main.js), adres #/sayfa olarak kısa kalır
  if (langChanged && reloadOnLang && LANG !== ui.lang) {
    const u = new URL(location.href);
    u.searchParams.set('lang', ui.lang);
    location.replace(u.toString());
  }
}
applyTheme();

// Tercihi router'a yaz (kalıcı; her tarayıcıda ve oturumda aynı)
export async function savePref(k, v) {
  setUi({ [k]: v }, { reloadOnLang: false });
  try { const { hx } = await import('./api'); setUi(await hx('ui_set', { [k]: v }), { reloadOnLang: false }); } catch { /* oturum yoksa yalnız tarayıcıda kalır */ }
}
