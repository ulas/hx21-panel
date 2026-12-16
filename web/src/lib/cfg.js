import { t as $t } from './i18n';
// Şema tabanlı UCI erişimi (backend: hx21.cfg_*). Doğrulama sunucudadır;
// burada yalnız biçim dönüşümleri yapılır.
import { hx } from './api';
import { afterApply } from './store';

export async function getCfg(config) {
  return hx('cfg_get', { config });
}

export const byType = (sections, type) => (sections || []).filter((s) => s['.type'] === type);

// UCI değeri → form değeri
export function toForm(fields, s = {}) {
  const v = {};
  for (const f of fields) {
    const raw = s[f.key];
    if (f.type === 'bool') v[f.key] = raw == null ? !!f.def : (raw === '1' || raw === 'on' || raw === true || raw === 'true' || raw === 'yes');
    else if (f.type === 'list' || f.type === 'multi') v[f.key] = raw == null ? [] : Array.isArray(raw) ? [...raw] : String(raw).split(/\s+/).filter(Boolean);
    else v[f.key] = raw == null ? (f.def ?? '') : String(raw);
  }
  return v;
}

// form değeri → backend değerleri (boş = sil)
export function fromForm(fields, v, visibleOnly = true) {
  const out = {};
  for (const f of fields) {
    if (f.readonly) continue;
    if (visibleOnly && f.show && !f.show(v)) { out[f.key] = ''; continue; }
    const x = v[f.key];
    if (f.type === 'bool') out[f.key] = !!x;
    else if (f.type === 'list' || f.type === 'multi') out[f.key] = (x || []).map((s) => String(s).trim()).filter(Boolean);
    else if (f.type === 'number') out[f.key] = x === '' || x == null ? '' : Number(x);
    else out[f.key] = x == null ? '' : String(x).trim();
  }
  return out;
}

export async function saveSection(config, { section, type, name, values }) {
  const r = await hx('cfg_set', { config, ...(section ? { section } : { type }), ...(name ? { name } : {}), values });
  afterApply(r, $t('Kaydedildi, uygulanıyor…'));
  return r;
}

export async function deleteSection(config, section) {
  const r = await hx('cfg_del', { config, section });
  afterApply(r, $t('Silindi'));
  return r;
}

export async function moveSection(config, section, dir) {
  const r = await hx('cfg_move', { config, section, dir });
  afterApply(r, $t('Sıra değişti'));
  return r;
}

export const asList = (x) => (x == null ? [] : Array.isArray(x) ? x : String(x).split(/\s+/).filter(Boolean));
export const yes = (x) => x === '1' || x === 'on' || x === true;
