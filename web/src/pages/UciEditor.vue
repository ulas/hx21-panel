<script setup>
// Gelişmiş ayarlar: /etc/config altındaki her dosyayı bölüm bölüm düzenler (LuCI'deki UCI düzenleyici gibi).
// Panelde ayrı sayfası olmayan paketlerin ayarları da buradan değiştirilir.
import { t as $t } from '../lib/i18n';
import { computed, ref, watch } from 'vue';
import { Plus, Pencil, Trash2, X, Eye, EyeOff } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toastErr, ask, afterApply } from '../lib/store';
import { useLoad } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Modal from '../ui/Modal.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';

const files = useLoad(async () => (await hx('uci_files')).files);
let saved = ''; try { saved = sessionStorage.getItem('hx21.uci') || ''; } catch { /* */ }
const cur = ref(saved);   // seçili dosya adrese (?c=) değil oturum deposuna yazılır
const q = ref('');
watch(files.data, (f) => { if (f && !cur.value) cur.value = f.find((x) => x.name === 'network') ? 'network' : f[0]?.name || ''; });
watch(cur, (c) => { if (c) try { sessionStorage.setItem('hx21.uci', c); } catch { /* */ } });
const shown = ref(null), sLoading = ref(false), sError = ref('');
async function load() {
  if (!cur.value) return;
  sLoading.value = true; sError.value = '';
  try { shown.value = await hx('uci_show', { config: cur.value }); } catch (e) { sError.value = e.message; } finally { sLoading.value = false; }
}
watch(cur, load, { immediate: true });
// Parola, anahtar, token gibi değerler gizli gösterilir; göz simgesiyle tek tek açılır
const SECRET = /(pass|key|secret|token|psk|auth)/i;
const isSecret = (k) => SECRET.test(k);
const shownKeys = ref(new Set());
const vis = (id) => shownKeys.value.has(id);
function reveal(id) { const n = new Set(shownKeys.value); n.has(id) ? n.delete(id) : n.add(id); shownKeys.value = n; }
watch(cur, () => { shownKeys.value = new Set(); });
const opts = (s) => Object.keys(s).filter((k) => !k.startsWith('.'));
const val = (v) => (Array.isArray(v) ? v.join(', ') : v);
const sections = computed(() => {
  const f = q.value.trim().toLowerCase();
  const all = shown.value?.sections || [];
  if (!f) return all;
  return all.filter((s) => [s['.name'], s['.type'], ...opts(s).flatMap((k) => [k, isSecret(k) ? '' : val(s[k])])].some((x) => String(x).toLowerCase().includes(f)));
});

// ── düzenleme penceresi: her satır = bir ayar (liste ise satır başına bir değer)
const ed = ref(null), busy = ref(false);
function openEdit(s) {
  ed.value = s
    ? { section: s['.name'], type: s['.type'], anon: s['.anonymous'], rows: opts(s).map((k) => ({ k, orig: k, list: Array.isArray(s[k]), v: Array.isArray(s[k]) ? s[k].join('\n') : s[k] })) }
    : { section: null, type: '', name: '', rows: [{ k: '', v: '', list: false }] };
}
async function save() {
  const e = ed.value, set = {}, del = [];
  for (const r of e.rows) {
    const k = r.k.trim();
    if (!k) continue;
    set[k] = r.list ? r.v.split('\n').map((x) => x.trim()).filter(Boolean) : r.v;
    if (r.orig && r.orig !== k) del.push(r.orig);
  }
  if (e.section) {
    const keep = new Set(Object.keys(set));
    for (const r of e.removed || []) if (!keep.has(r)) del.push(r);
  }
  busy.value = true;
  try {
    const r = await hx('uci_edit', { config: cur.value, ...(e.section ? { section: e.section } : { type: e.type.trim(), name: e.name.trim() }), set, del });
    afterApply(r, $t('Kaydedildi, uygulanıyor…'));
    ed.value = null; load();
  } catch (x) { toastErr(x); } finally { busy.value = false; }
}
function removeRow(i) {
  const r = ed.value.rows[i];
  if (r.orig) (ed.value.removed ||= []).push(r.orig);
  ed.value.rows.splice(i, 1);
}
async function delSec(s) {
  if (!(await ask({ title: $t('Bölümü sil'), text: $t('{0} yapılandırmasındaki "{1}" bölümü silinecek.', cur.value, s['.anonymous'] ? s['.type'] : s['.name']), okText: $t('Sil'), danger: true }))) return;
  try { afterApply(await hx('uci_delsec', { config: cur.value, section: s['.name'] }), $t('Silindi')); load(); } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Gelişmiş ayarlar') }}</h1><p>{{ $t('/etc/config altındaki tüm yapılandırma dosyaları. Kurduğunuz her paketin ayarları burada görünür.') }}</p></div></div>
  <div class="note" style="margin-bottom:16px">{{ $t('Değerler doğrudan yazılır ve ilgili hizmet yeniden yüklenir. Ağ, güvenlik duvarı, kablosuz ve DHCP değişiklikleri 90 sn içinde onaylanmazsa geri alınır.') }}</div>
  <Busy :loading="files.loading.value && !files.data.value" :error="files.error.value">
    <div class="uci">
      <div class="card uci-files">
        <div class="card-h"><h2>{{ $t('Dosyalar') }}</h2></div>
        <nav>
          <button v-for="f in files.data.value || []" :key="f.name" class="uci-f" :class="{ on: f.name === cur }" :aria-current="f.name === cur ? 'page' : null" @click="cur = f.name">{{ f.name }}</button>
        </nav>
      </div>
      <div class="uci-main">
        <div class="row" style="gap:10px;margin-bottom:12px">
          <input class="inp" style="max-width:280px" v-model="q" :placeholder="$t('Bölüm ya da ayar ara')" :aria-label="$t('Bölüm ya da ayar ara')" />
          <button class="btn btn-primary btn-sm right" :disabled="!cur" @click="openEdit(null)"><Plus />{{ $t('Bölüm ekle') }}</button>
        </div>
        <Busy :loading="sLoading && !shown" :error="sError">
          <div v-for="s in sections" :key="s['.name']" class="card uci-sec">
            <div class="card-h"><h2><span class="mono">{{ s['.type'] }}</span> <span v-if="!s['.anonymous']" class="muted mono">'{{ s['.name'] }}'</span></h2>
              <span class="right row" style="gap:4px">
                <button class="ibtn" :aria-label="$t('Bölümü düzenle') + ' ' + s['.name']" :title="$t('Düzenle')" @click="openEdit(s)"><Pencil /></button>
                <button class="ibtn danger" :aria-label="$t('Bölümü sil') + ' ' + s['.name']" :title="$t('Sil')" @click="delSec(s)"><Trash2 /></button>
              </span></div>
            <div class="card-b">
              <table class="uci-t"><tbody>
                <tr v-for="k in opts(s)" :key="k"><th class="mono">{{ k }}</th><td class="mono"><template v-if="isSecret(k) && !vis(s['.name'] + '.' + k)"><span class="muted">••••••••</span></template>
                  <template v-else-if="Array.isArray(s[k])"><span v-for="(x, i) in s[k]" :key="i" class="badge">{{ x }}</span></template><template v-else>{{ s[k] }}</template>
                  <button v-if="isSecret(k)" class="ibtn ghost-ico" :aria-label="(vis(s['.name'] + '.' + k) ? $t('Gizle') : $t('Göster')) + ' ' + k" :title="vis(s['.name'] + '.' + k) ? $t('Gizle') : $t('Göster')" @click="reveal(s['.name'] + '.' + k)"><EyeOff v-if="vis(s['.name'] + '.' + k)" /><Eye v-else /></button></td></tr>
                <tr v-if="!opts(s).length"><td class="muted small">{{ $t('Ayar yok') }}</td></tr>
              </tbody></table>
            </div>
          </div>
          <div v-if="shown && !sections.length" class="card"><div class="empty">{{ $t('Kayıt yok') }}</div></div>
        </Busy>
      </div>
    </div>
  </Busy>

  <Modal v-if="ed" :title="ed.section ? `${cur}: ${ed.anon ? ed.type : ed.section}` : $t('Yeni bölüm: {0}', cur)" wide @close="ed = null">
    <div v-if="!ed.section" class="form" style="margin-bottom:14px">
      <Field :label="$t('Bölüm türü')"><input class="inp mono" v-model="ed.type" :aria-label="$t('Bölüm türü')" :placeholder="$t('ör. rule')" /></Field>
      <Field :label="$t('Ad')" :hint="$t('İsteğe bağlı; boş bırakılırsa adsız bölüm')"><input class="inp mono" v-model="ed.name" :aria-label="$t('Ad')" /></Field>
    </div>
    <table class="uci-ed"><thead><tr><th>{{ $t('Ayar') }}</th><th>{{ $t('Değer') }}</th><th>{{ $t('Liste') }}</th><th></th></tr></thead>
      <tbody>
        <tr v-for="(r, i) in ed.rows" :key="i">
          <td><input class="inp mono" v-model="r.k" :aria-label="$t('Ayar adı')" /></td>
          <td><textarea v-if="r.list" class="inp mono" rows="3" v-model="r.v" :aria-label="$t('Değerler (satır başına bir)')" /><div v-else-if="isSecret(r.k)" class="inp-group"><input class="inp mono" :type="r.show ? 'text' : 'password'" v-model="r.v" autocomplete="off" :aria-label="$t('Değer') + ' ' + r.k" />
            <button type="button" class="icon-btn" :aria-label="r.show ? $t('Gizle') : $t('Göster')" @click="r.show = !r.show"><EyeOff v-if="r.show" /><Eye v-else /></button></div>
            <input v-else class="inp mono" v-model="r.v" :aria-label="$t('Değer') + ' ' + r.k" /></td>
          <td><Toggle v-model="r.list" :label="$t('Liste')" /></td>
          <td><button class="ibtn danger" :aria-label="$t('Ayarı kaldır') + ' ' + r.k" @click="removeRow(i)"><X /></button></td>
        </tr>
      </tbody></table>
    <button class="btn btn-soft btn-sm" style="margin-top:10px" @click="ed.rows.push({ k: '', v: '', list: false })"><Plus />{{ $t('Ayar ekle') }}</button>
    <template #footer>
      <button class="btn btn-ghost" @click="ed = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="busy" @click="save"><span v-if="busy" class="spin" />{{ $t('Kaydet') }}</button>
    </template>
  </Modal>
</template>

<style scoped>
.uci { display: grid; grid-template-columns: 200px minmax(0, 1fr); gap: 16px; align-items: start; }
.uci-files nav { display: flex; flex-direction: column; padding: 6px; max-height: 70vh; overflow: auto; }
.uci-f { text-align: left; border: 0; background: none; padding: 7px 12px; border-radius: 6px; font: inherit; color: var(--ink-2); cursor: pointer; }
.uci-f:hover { background: var(--muted); }
.uci-f.on { background: var(--sage-a10); color: var(--sage-strong); font-weight: 600; }
.uci-sec { margin-bottom: 12px; }
.uci-sec h2 { font-size: 14px; }
.uci-t { border-collapse: collapse; width: 100%; font-size: 13px; }
.uci-t th { text-align: left; font-weight: 500; color: var(--muted-fg); padding: 3px 16px 3px 0; width: 30%; vertical-align: top; white-space: nowrap; }
.uci-t td { padding: 3px 0; word-break: break-all; }
.uci-t .badge { margin: 0 4px 4px 0; font-weight: 500; }
.uci-ed { width: 100%; border-collapse: collapse; }
.uci-ed th { text-align: left; font-size: 12px; color: var(--muted-fg); font-weight: 500; padding: 0 6px 6px; }
.uci-ed td { padding: 3px 6px; vertical-align: top; }
.uci-ed td:first-child { width: 32%; }
@media (max-width: 760px) { .uci { grid-template-columns: 1fr; } .uci-files nav { flex-direction: row; flex-wrap: wrap; max-height: none; } }
</style>
