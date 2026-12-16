<script setup>
import { t as $t } from '../lib/i18n';
import { computed, onUnmounted, ref, watch } from 'vue';
import { RefreshCw, Trash2, Search, ArrowUpCircle, TriangleAlert, PackagePlus } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toastErr, ask, app, loadCaps } from '../lib/store';
import { useLoad, duration } from '../lib/util';
import { useJob } from '../lib/job';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import Modal from '../ui/Modal.vue';

const tab = ref('installed');
const q = ref('');
const { data, loading, error, reload } = useLoad(() => hx('pkg_list', {}));
const rows = computed(() => (data.value?.packages || []).filter((p) => !q.value || p.name.includes(q.value.toLowerCase())));
const prot = computed(() => new Set(data.value?.protected || []));

// ── yazarken açılan liste (otomatik tamamlama) ──
const aq = ref(''), sug = ref([]), sugOpen = ref(false), sugIdx = ref(-1), searching = ref(false), age = ref(undefined);
let timer = null, seq = 0;
watch(aq, (v) => {
  clearTimeout(timer);
  const s = v.trim();
  if (s.length < 2 || !/^[A-Za-z0-9._+-]+$/.test(s)) { sug.value = []; sugOpen.value = false; return; }
  timer = setTimeout(() => lookup(s), 300);
});
async function lookup(s) {
  const my = ++seq;
  searching.value = true;
  try {
    const r = await hx('pkg_list', { query: s, available: true, limit: 20 }, { timeout: 30000 });
    if (my !== seq) return; // daha yeni bir arama başladı
    sug.value = r.packages; age.value = r.lists_age; sugOpen.value = true; sugIdx.value = r.packages.length ? 0 : -1;
  } catch (e) { if (my === seq) toastErr(e); } finally { if (my === seq) searching.value = false; }
}
function key(e) {
  if (!sugOpen.value || !sug.value.length) return;
  if (e.key === 'ArrowDown') { e.preventDefault(); sugIdx.value = (sugIdx.value + 1) % sug.value.length; }
  else if (e.key === 'ArrowUp') { e.preventDefault(); sugIdx.value = (sugIdx.value - 1 + sug.value.length) % sug.value.length; }
  else if (e.key === 'Enter') { e.preventDefault(); if (sug.value[sugIdx.value]) choose(sug.value[sugIdx.value]); }
  else if (e.key === 'Escape') { sugOpen.value = false; }
}
const blurSoon = () => setTimeout(() => { sugOpen.value = false; }, 150);

// liste yaşı: hiç indirilmemiş ya da 1 günden eski → uyarı
const listsInfo = ref(null);
async function loadListsInfo() {
  try { const r = await hx('pkg_list', { query: 'zz', available: true, limit: 1 }, { timeout: 30000 }); listsInfo.value = r.lists_age ?? null; age.value = r.lists_age; }
  catch { /* */ }
}
const stale = computed(() => age.value === null || (typeof age.value === 'number' && age.value > 86400));
watch(tab, (t) => { if (t === 'available' && age.value === undefined) loadListsInfo(); if (t === 'updates' && !upd.value) loadUpd(); });

// ── seçince kurulum onayı ──
const pick = ref(null), pickInfo = ref(null);
async function choose(p) {
  sugOpen.value = false;
  pick.value = p; pickInfo.value = null;
  try { pickInfo.value = await hx('pkg_info', { name: p.name }, { timeout: 30000 }); } catch { pickInfo.value = { desc: '' }; }
}

// ── güncellemeler ──
const upd = ref(null), updLoading = ref(false);
async function loadUpd() {
  updLoading.value = true;
  try { const r = await hx('pkg_upgradable', {}, { timeout: 60000 }); upd.value = r.packages; if (r.lists_age !== undefined) age.value = r.lists_age; }
  catch (e) { toastErr(e); } finally { updLoading.value = false; }
}

const { job, start, stop } = useJob();
onUnmounted(() => { stop(); clearTimeout(timer); });
const after = () => { reload(); loadCaps().catch(() => {}); if (upd.value) loadUpd(); if (aq.value.trim().length >= 2) lookup(aq.value.trim()); };
async function update() {
  try { await start('pkg_update', {}, $t('Paket listesi güncelleniyor'), () => { age.value = 0; after(); }); } catch (e) { toastErr(e); }
}
async function install() {
  const p = pick.value;
  pick.value = null;
  try { await start('pkg_install', { name: p.name }, $t('{0} kuruluyor', p.name), after); } catch (e) { toastErr(e); }
}
async function remove(p) {
  if (!(await ask({ title: $t('Paket kaldır'), text: $t('{0} kaldırılacak. Ona bağlı paketler de kaldırılabilir.', p.name), okText: $t('Kaldır'), danger: true }))) return;
  try { await start('pkg_remove', { name: p.name }, $t('{0} kaldırılıyor', p.name), after); } catch (e) { toastErr(e); }
}
async function upgrade(p) {
  const text = p.risky
    ? $t('{0} çekirdek/sistem paketidir; OpenWrt bunları firmware yükseltmesiyle güncellemeyi önerir. Paket yöneticisiyle güncellemek router\'ın açılmamasına yol açabilir.', p.name)
    : $t('{0} {1} sürümünden {2} sürümüne güncellenecek.', p.name, p.installed_version, p.version);
  if (!(await ask({ title: $t('Paketi güncelle'), text, okText: $t('Güncelle'), danger: !!p.risky }))) return;
  try { await start('pkg_upgrade', { name: p.name }, $t('{0} güncelleniyor', p.name), after); } catch (e) { toastErr(e); }
}
const ageText = computed(() => (age.value == null ? '' : duration(age.value)));
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Paketler') }}</h1><p>{{ app.caps?.pkg === 'apk' ? 'apk' : 'opkg' }} {{ $t('paket yöneticisi ·') }} {{ data?.total ?? '…' }} {{ $t('kurulu paket') }}</p></div>
    <button class="btn btn-soft right" :disabled="job.running" @click="update"><RefreshCw />{{ $t('Listeyi güncelle') }}</button></div>
  <Tabs v-model="tab" :tabs="[['installed', $t('Kurulu')], ['available', $t('Yeni paket bul')], ['updates', upd?.length ? $t('Güncellemeler ({0})', upd.length) : $t('Güncellemeler')]]" />

  <template v-if="tab === 'installed'">
    <input class="inp" v-model="q" :placeholder="$t('Kurulu paketlerde ara')" :aria-label="$t('Kurulu paketlerde ara')" style="max-width:320px;margin-bottom:12px" />
    <Busy :loading="loading && !data" :error="error">
      <div class="tbl-wrap">
        <table class="tbl">
          <thead><tr><th>{{ $t('Paket') }}</th><th>{{ $t('Sürüm') }}</th><th></th></tr></thead>
          <tbody>
            <tr v-for="p in rows" :key="p.name">
              <td><b>{{ p.name }}</b></td><td class="mono small">{{ p.version }}</td>
              <td class="act"><span v-if="prot.has(p.name)" class="small muted">{{ $t('gerekli') }}</span>
                <button v-else class="ibtn danger" :disabled="job.running" @click="remove(p)" :aria-label="$t('Kaldır') + ' ' + p.name" :title="$t('Kaldır')"><Trash2 /></button></td>
            </tr>
          </tbody>
        </table>
      </div>
    </Busy>
  </template>

  <template v-else-if="tab === 'available'">
    <div v-if="stale" class="note" style="margin-bottom:12px;max-width:640px">
      <TriangleAlert />
      <div class="grow">{{ age === null ? $t('Paket listesi henüz indirilmemiş; arama sonuç vermeyebilir.') : $t('Paket listesi {0} önce indirildi; yeni sürümler görünmeyebilir.', ageText) }}</div>
      <button class="btn btn-soft btn-sm" :disabled="job.running" @click="update"><RefreshCw />{{ $t('Listeyi güncelle') }}</button>
    </div>
    <div class="ac" style="max-width:640px">
      <div class="inp-group">
        <input class="inp" v-model="aq" role="combobox" aria-autocomplete="list" :aria-expanded="sugOpen" aria-controls="pkg-sug"
          :aria-activedescendant="sugIdx >= 0 ? 'sug-' + sugIdx : null" autocomplete="off" spellcheck="false"
          :placeholder="$t('Paket adı yazın (ör. adblock, sqm, wireguard)')" :aria-label="$t('Paket ara')"
          @keydown="key" @focus="sug.length && (sugOpen = true)" @blur="blurSoon" />
        <span class="icon-btn" aria-hidden="true"><span v-if="searching" class="spin" /><Search v-else /></span>
      </div>
      <ul v-if="sugOpen" id="pkg-sug" class="ac-list" role="listbox">
        <li v-for="(p, i) in sug" :id="'sug-' + i" :key="p.name" role="option" :aria-selected="i === sugIdx" :class="{ on: i === sugIdx }"
          @mousedown.prevent="choose(p)" @mouseenter="sugIdx = i">
          <PackagePlus class="ac-ico" />
          <span class="grow"><b>{{ p.name }}</b><span v-if="p.desc" class="small muted"> — {{ p.desc }}</span></span>
          <span class="mono small muted">{{ p.version }}</span>
          <span v-if="p.installed" class="badge ok">{{ $t('kurulu') }}</span>
        </li>
        <li v-if="!sug.length" class="ac-empty">{{ $t('Sonuç yok') }}<template v-if="stale"> · {{ $t('önce listeyi güncelleyin') }}</template></li>
      </ul>
    </div>
    <p class="small muted" style="margin-top:8px">{{ $t('En az 2 harf yazın; ok tuşlarıyla gezinip Enter ile seçin.') }}</p>
  </template>

  <template v-else>
    <div class="row" style="margin-bottom:12px">
      <span class="small muted">{{ $t('Yeni sürümü olan kurulu paketler. Çekirdek/sistem paketleri firmware yükseltmesiyle güncellenmelidir.') }}</span>
      <button class="btn btn-soft btn-sm right" :disabled="updLoading" @click="loadUpd"><span v-if="updLoading" class="spin" /><RefreshCw v-else />{{ $t('Yenile') }}</button>
    </div>
    <div v-if="stale" class="note" style="margin-bottom:12px"><TriangleAlert /><div class="grow">{{ $t('Güncellemeleri görmek için önce paket listesini güncelleyin.') }}</div>
      <button class="btn btn-soft btn-sm" :disabled="job.running" @click="update"><RefreshCw />{{ $t('Listeyi güncelle') }}</button></div>
    <Busy :loading="updLoading && !upd">
      <div class="tbl-wrap" v-if="upd">
        <table class="tbl">
          <thead><tr><th>{{ $t('Paket') }}</th><th>{{ $t('Kurulu sürüm') }}</th><th>{{ $t('Yeni sürüm') }}</th><th></th></tr></thead>
          <tbody>
            <tr v-for="p in upd" :key="p.name">
              <td><b>{{ p.name }}</b> <span v-if="p.risky" class="badge warn" :title="$t('OpenWrt bu paketin firmware yükseltmesiyle güncellenmesini önerir')">{{ $t('firmware ile') }}</span></td>
              <td class="mono small">{{ p.installed_version }}</td><td class="mono small"><b>{{ p.version }}</b></td>
              <td class="act"><button class="ibtn primary" :disabled="job.running" @click="upgrade(p)" :aria-label="$t('Güncelle') + ' ' + p.name" :title="$t('Güncelle')"><ArrowUpCircle /></button></td>
            </tr>
            <tr v-if="!upd.length"><td colspan="4" class="empty">{{ $t('Tüm paketler güncel') }}</td></tr>
          </tbody>
        </table>
      </div>
    </Busy>
  </template>

  <Modal v-if="pick" :title="$t('Paket kur')" @close="pick = null">
    <div class="kv">
      <span>{{ $t('Paket') }}</span><b>{{ pick.name }}</b>
      <span>{{ $t('Sürüm') }}</span><b class="mono">{{ pick.version }}</b>
      <span v-if="pickInfo?.size">{{ $t('Kurulu boyut') }}</span><b v-if="pickInfo?.size">{{ pickInfo.size }}</b>
    </div>
    <p v-if="!pickInfo" class="small muted" style="margin-top:10px"><span class="spin" /> {{ $t('Ayrıntılar alınıyor…') }}</p>
    <p v-else-if="pickInfo.desc || pick.desc" style="margin-top:10px">{{ pickInfo.desc || pick.desc }}</p>
    <p class="note" style="margin-top:12px" v-if="pick.installed">{{ $t('Bu paket zaten kurulu.') }}</p>
    <p class="small muted" style="margin-top:12px">{{ $t('Gerekli bağımlılıklar da kurulur. Flash alanının yeterli olduğundan emin olun.') }}</p>
    <template #footer>
      <button class="btn btn-ghost" @click="pick = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="pick.installed || job.running" @click="install">{{ $t('Kur') }}</button>
    </template>
  </Modal>

  <Modal v-if="job.open" :title="job.title" wide :closable="!job.running" @close="job.open = false">
    <div class="row" style="margin-bottom:8px"><span v-if="job.running" class="spin" />
      <span v-if="job.running">{{ $t('Çalışıyor…') }}</span><span v-else-if="job.rc === 0" class="badge ok">{{ $t('Tamamlandı') }}</span><span v-else class="badge off">{{ $t('Hata (kod') }} {{ job.rc }})</span></div>
    <pre class="logbox" style="max-height:360px">{{ job.log || '…' }}</pre>
    <template #footer><button class="btn btn-primary" :disabled="job.running" @click="job.open = false">{{ $t('Kapat') }}</button></template>
  </Modal>
</template>

<style>
.ac { position: relative; }
.ac-list { position: absolute; left: 0; right: 0; top: calc(100% + 4px); z-index: 30; list-style: none; margin: 0; padding: 4px; max-height: 380px; overflow-y: auto;
  background: var(--surface); border: 1px solid var(--border); border-radius: 8px; box-shadow: 0 10px 30px rgb(0 0 0 / .14); }
.ac-list li { display: flex; align-items: center; gap: 10px; padding: 7px 10px; border-radius: 6px; cursor: pointer; }
.ac-list li.on { background: var(--beige); }
.ac-list .ac-ico { width: 16px; height: 16px; color: var(--muted-fg); flex: none; }
.ac-list .ac-empty { color: var(--muted-fg); cursor: default; }
</style>
