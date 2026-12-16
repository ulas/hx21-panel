<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref, watch } from 'vue';
import { RotateCcw } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { getCfg, byType, toForm, fromForm, saveSection } from '../lib/cfg';
import { toast, toastErr } from '../lib/store';
import { useLoad, usePoll, bytes } from '../lib/util';
import { BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';

const tab = ref('general');
const { data, loading, error, reload } = useLoad(async () => (await getCfg('adblock-fast')).sections);
const st = ref(null);
usePoll(async () => { st.value = await hx('adblock_status'); }, 5000);

const fields = [
  BOOLDEF('enabled', $t('Reklam engelleme açık')),
  { key: 'dns', label: $t('DNS çözücü yöntemi'), type: 'select', options: o(['dnsmasq.servers', $t('dnsmasq servers (önerilir)')], ['dnsmasq.conf', 'dnsmasq conf'], ['dnsmasq.addnhosts', 'dnsmasq addnhosts'], ['dnsmasq.nftset', 'dnsmasq nftset'], ['dnsmasq.ipset', 'dnsmasq ipset'], ['smartdns.domainset', 'smartdns'], ['unbound.adb_list', 'unbound']) },
  BOOLDEF('force_dns', $t('Cihazları yönlendiricinin DNS\'ini kullanmaya zorla'), true),
  { key: 'allowed_domain', label: $t('İzin verilen alanlar'), type: 'list', placeholder: 'ornek.com' },
  { key: 'blocked_domain', label: $t('Engellenen alanlar'), type: 'list', placeholder: 'reklam.ornek.com' },
  { key: 'parallel_downloads', label: $t('Eşzamanlı indirme'), type: 'number', min: 1, max: 16 },
  BOOLDEF('compressed_cache', $t('Önbelleği sıkıştır (RAM tasarrufu)')),
  BOOLDEF('config_update_enabled', $t('Liste adreslerini otomatik güncelle')),
  { key: 'verbosity', label: $t('Ayrıntı düzeyi'), type: 'select', options: o(['0', $t('Sessiz')], ['1', 'Normal'], ['2', $t('Ayrıntılı')]) },
];
const model = ref(null), sec = ref(''), saving = ref(false), busy = ref('');
watch(data, (d) => { const s = byType(d, 'adblock-fast')[0]; sec.value = s?.['.name'] || 'config'; model.value = toForm(fields, s || {}); });
async function save() {
  saving.value = true;
  try { await saveSection('adblock-fast', { section: sec.value, type: 'adblock-fast', values: fromForm(fields, model.value) }); reload(); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}
async function svc(action) {
  busy.value = action;
  try { const r = await hx('service_action', { name: 'adblock-fast', action }, { timeout: 120000 }); if (r.ok === false) throw new Error($t('İşlem başarısız')); toast($t('adblock-fast yeniden başlatıldı, listeler indiriliyor')); }
  catch (e) { toastErr(e); } finally { busy.value = ''; }
}
const urlFields = [
  { key: 'name', label: $t('Ad') }, { key: 'url', label: $t('Adres'), placeholder: 'https://…' },
  { key: 'action', label: $t('Tür'), type: 'select', options: o(['block', $t('Engelleme listesi')], ['allow', $t('İzin listesi')]) },
];
const statusText = computed(() => {
  const s = st.value;
  if (!s) return '—';
  return { statusStarted: $t('Çalışıyor'), statusStopped: $t('Durdu'), statusDownloading: $t('Listeler indiriliyor'), statusProcessing: $t('İşleniyor'), statusFail: $t('Hata'), statusError: $t('Hata') }[s.status] || s.status || (s.running ? $t('Çalışıyor') : $t('Durdu'));
});
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Reklam Engelleme') }}</h1><p>adblock-fast: DNS tabanlı reklam ve izleyici engelleme.</p></div>
    <button class="btn btn-soft right" :disabled="!!busy" @click="svc('restart')"><span v-if="busy" class="spin" /><RotateCcw v-else />{{ $t('Listeleri yenile') }}</button></div>
  <div class="grid g3" style="margin-bottom:16px" v-if="st">
    <div class="panel"><div class="stat-label">{{ $t('Durum') }}</div><div class="big">{{ statusText }}</div></div>
    <div class="panel"><div class="stat-label">{{ $t('Açılışta') }}</div><div class="big">{{ st.enabled ? $t('Evet') : $t('Hayır') }}</div></div>
    <div class="panel"><div class="stat-label">{{ $t('Bilgi') }}</div><div class="small">{{ st.stats || st.message || '—' }}</div></div>
  </div>
  <Tabs v-model="tab" :tabs="[['general', $t('Ayarlar')], ['lists', $t('Engelleme listeleri')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <div v-if="tab === 'general' && model" class="panel"><div class="panel-h"><h2>{{ $t('Ayarlar') }}</h2></div>
        <SchemaForm :fields="fields" :model="model" :uci="['adblock-fast', 'adblock-fast', sec]" />
        <div class="row" style="margin-top:16px"><button class="btn btn-primary right" :disabled="saving" @click="save"><span v-if="saving" class="spin" />{{ $t('Kaydet ve uygula') }}</button></div>
      </div>
      <CrudList v-if="tab === 'lists'" config="adblock-fast" type="file_url" noun="liste" :sections="data" :fields="urlFields" toggle="enabled" wide
        :defaults="{ action: 'block', enabled: '1' }"
        :columns="[{ label: $t('Ad'), value: (s) => s.name }, { label: $t('Tür'), value: (s) => (s.action === 'allow' ? 'izin' : 'engel') }, { label: $t('Adres'), value: (s) => s.url, small: true },
                   { label: $t('Boyut'), value: (s) => (s.size ? bytes(+s.size) : '') }]" @changed="reload" />
    </template>
  </Busy>
</template>
