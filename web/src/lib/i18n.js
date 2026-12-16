// Çeviri: kaynak metin Türkçe; İngilizce seçiliyse sözlükten karşılığı gelir.
// Dil değişince sayfa yeniden yüklenir, bu yüzden modül düzeyindeki t() çağrıları da doğru dilde olur.
// Değişken parçalar {0}, {1}… ile yazılır: t('{0} cihaz', n)
// Aynı Türkçe metin iki anlamda geçiyorsa bağlam eklenir: t('Başlangıç||sayfa') → TR "Başlangıç", EN ayrı karşılık
import EN from '../i18n/en.json';

let lang = 'en';
try { lang = JSON.parse(localStorage.getItem('hx21.ui') || '{}').lang || 'en'; } catch { /* */ }
try { const q = new URLSearchParams(location.search).get('lang'); if (q === 'tr' || q === 'en') lang = q; } catch { /* */ }
export const LANG = lang;

const fill = (s, a) => (a.length ? s.replace(/\{(\d+)\}/g, (m, i) => (a[i] ?? '')) : s);

export function t(s, ...a) {
  if (s == null) return s;
  if (lang === 'en' && typeof s === 'string') return fill(EN[s] ?? s.split('||')[0], a);
  return fill(String(s).split('||')[0], a);
}

// Sunucudan gelen (Türkçe) hata/iletileri çevir: tam eşleşme ya da {n} kalıpları
let PATS = null;
export function tMsg(m) {
  if (lang !== 'en' || typeof m !== 'string') return m;
  if (EN[m]) return EN[m];
  PATS ||= Object.keys(EN).filter((k) => /\{\d\}/.test(k)).map((k) => {
    const re = new RegExp('^' + k.replace(/[.*+?^$()|[\]\\]/g, '\\$&').replace(/\\?\{(\d)\\?\}/g, '(.+?)') + '$');
    return [re, EN[k]];
  });
  for (const [re, en] of PATS) { const x = re.exec(m); if (x) return fill(en, x.slice(1)); }
  return m;
}
