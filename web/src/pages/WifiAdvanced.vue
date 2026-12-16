<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Radar } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { getCfg, byType, asList } from '../lib/cfg';
import { toastErr, afterApply } from '../lib/store';
import { useLoad, bandLabel } from '../lib/util';
import { ENC, HTMODES, BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import Modal from '../ui/Modal.vue';
import Field from '../ui/Field.vue';
import PassInput from '../ui/PassInput.vue';
import Signal from '../ui/Signal.vue';
import CrudList from '../ui/CrudList.vue';

const tab = ref('ssids');
const { data, loading, error, reload } = useLoad(async () => {
  const [w, n] = await Promise.all([getCfg('wireless'), getCfg('network')]);
  return { sections: w.sections, nets: byType(n.sections, 'interface').map((s) => s['.name']).filter((x) => x !== 'loopback') };
});
const radios = computed(() => byType(data.value?.sections, 'wifi-device'));
const radioOpts = () => radios.value.map((r) => [r['.name'], `${r['.name']} (${bandLabel(r.band)})`]);
const needKey = (v) => ['psk', 'psk2', 'psk-mixed', 'sae', 'sae-mixed'].includes(v.encryption);
const isMode = (...m) => (v) => m.includes(v.mode || 'ap');

const radioFields = [
  BOOLDEF('disabled', $t('Radyoyu kapat')),
  { key: 'channel', label: $t('Kanal'), placeholder: $t('auto ya da 36') },
  { key: 'htmode', label: $t('Kanal genişliği'), type: 'select', options: HTMODES },
  { key: 'txpower', label: $t('Verici gücü (dBm)'), type: 'number', min: 1, max: 30, placeholder: $t('boş = en yüksek') },
  { key: 'country', label: $t('Ülke kodu'), placeholder: 'TR' },
  { key: 'cell_density', label: $t('Hücre yoğunluğu'), type: 'select', options: o(['', $t('Kapalı')], ['1', 'Normal'], ['2', $t('Yüksek')], ['3', $t('Çok yüksek')]) },
  { key: 'distance', label: $t('Mesafe optimizasyonu (m)'), type: 'number', min: 0, max: 100000 },
  { key: 'beacon_int', label: $t('Beacon aralığı (TU)'), type: 'number', min: 15, max: 65535, placeholder: '100' },
  BOOLDEF('noscan', $t('Komşu taramasını atla (40 MHz zorla)')),
  BOOLDEF('legacy_rates', $t('802.11b hızlarına izin ver')),
  { key: 'log_level', label: $t('hostapd günlük düzeyi'), type: 'number', min: 0, max: 4 },
];
const ifaceFields = computed(() => [
  { key: 'device', label: $t('Radyo'), type: 'select', options: radioOpts },
  { key: 'mode', label: $t('Mod'), type: 'select', options: o(['ap', $t('Erişim noktası')], ['sta', $t('İstemci')], ['mesh', '802.11s mesh'], ['adhoc', 'Ad-hoc']) },
  { key: 'ssid', label: $t('Ağ adı (SSID)'), show: isMode('ap', 'sta', 'adhoc') },
  { key: 'mesh_id', label: $t('Mesh kimliği'), show: isMode('mesh') },
  { key: 'bssid', label: 'BSSID', placeholder: $t('yalnız bu erişim noktası'), show: isMode('sta') },
  { key: 'network', label: $t('Ağlar'), type: 'multi', options: () => (data.value?.nets || []).map((n) => [n, n]) },
  { key: 'encryption', label: $t('Güvenlik'), type: 'select', options: ENC },
  { key: 'key', label: $t('Parola'), type: 'password', show: needKey },
  BOOLDEF('hidden', $t('SSID\'yi gizle'), false, { show: isMode('ap') }),
  BOOLDEF('isolate', $t('İstemcileri birbirinden ayır'), false, { show: isMode('ap') }),
  { key: 'macfilter', label: $t('MAC süzgeci'), type: 'select', options: o(['', $t('Kapalı')], ['allow', $t('Yalnız listedekiler')], ['deny', $t('Listedekiler hariç')]), show: isMode('ap') },
  { key: 'maclist', label: $t('MAC listesi'), type: 'list', placeholder: 'aa:bb:cc:dd:ee:ff', show: (v) => v.macfilter === 'allow' || v.macfilter === 'deny' },
  BOOLDEF('ieee80211r', $t('Hızlı geçiş (802.11r)'), false, { show: isMode('ap') }),
  { key: 'ieee80211w', label: $t('Yönetim çerçevesi koruması'), type: 'select', options: o(['', $t('Varsayılan')], ['0', $t('Kapalı')], ['1', $t('İsteğe bağlı')], ['2', $t('Zorunlu')]) },
  BOOLDEF('wds', $t('WDS (4 adres)'), false, { show: isMode('ap', 'sta') }),
  { key: 'maxassoc', label: $t('En fazla istemci'), type: 'number', min: 1, max: 512, show: isMode('ap') },
  { key: 'max_inactivity', label: $t('Hareketsizlik zaman aşımı (sn)'), type: 'number', min: 1, max: 86400, show: isMode('ap') },
  BOOLDEF('disassoc_low_ack', $t('Zayıf bağlantıyı kopar'), true, { show: isMode('ap') }),
  { key: 'dtim_period', label: $t('DTIM aralığı'), type: 'number', min: 1, max: 255, show: isMode('ap') },
  BOOLDEF('wmm', 'WMM', true),
  BOOLDEF('short_preamble', $t('Kısa önsöz'), true),
  { key: 'ifname', label: $t('Arabirim adı'), placeholder: 'otomatik' },
]);
const encName = (e) => ENC.find((x) => x[0] === e)?.[1] || e || $t('Açık');

// İstemci modu: tara ve bağlan
const join = ref(null), joining = ref(false);
async function startScan(radio) {
  join.value = { radio, busy: true, list: [], pick: null, key: '', encryption: 'psk2' };
  try { join.value.list = (await hx('wifi_scan', { radio }, { timeout: 30000 })).results.filter((x) => x.ssid).sort((a, b) => b.signal - a.signal); }
  catch (e) { toastErr(e); join.value = null; return; }
  join.value.busy = false;
}
function pick(n) {
  const d = n.enc || '';
  join.value.pick = n;
  join.value.encryption = /SAE/.test(d) ? (/PSK/.test(d) ? 'sae-mixed' : 'sae') : /PSK/.test(d) ? 'psk2' : /OWE/.test(d) ? 'owe' : 'none';
  join.value.key = '';
}
async function doJoin() {
  joining.value = true;
  try {
    const j = join.value;
    const r = await hx('wifi_join', { radio: j.radio, ssid: j.pick.ssid, bssid: j.pick.bssid, encryption: j.encryption, key: j.key });
    join.value = null; afterApply(r, $t('Bağlanılıyor…')); reload();
  } catch (e) { toastErr(e); } finally { joining.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Kablosuz (gelişmiş)') }}</h1><p>{{ $t('Çoklu SSID, MAC süzgeci, istemci/mesh modu ve radyo ayrıntıları.') }}</p></div></div>
  <Tabs v-model="tab" :tabs="[['ssids', $t('Ağlar (SSID)')], ['radios', $t('Radyolar')], ['client', $t('İstemci modu')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <CrudList v-if="tab === 'ssids'" config="wireless" type="wifi-iface" :noun="$t('kablosuz ağ')" :sections="data.sections" :fields="ifaceFields" wide
        toggle="disabled" toggle-invert :defaults="{ device: radios[0]?.['.name'], mode: 'ap', network: ['lan'], encryption: 'psk2' }"
        :columns="[{ label: 'SSID', value: (s) => s.ssid || s.mesh_id || s['.name'] }, { label: $t('Radyo'), value: (s) => s.device }, { label: $t('Mod'), value: (s) => ({ ap: $t('Erişim noktası'), sta: $t('İstemci'), mesh: 'Mesh', adhoc: 'Ad-hoc' }[s.mode || 'ap']) },
                   { label: $t('Güvenlik'), value: (s) => encName(s.encryption) }, { label: $t('Ağ'), value: (s) => asList(s.network).join(' ') }, { label: $t('MAC süzgeci'), value: (s) => ({ allow: $t('izin listesi'), deny: $t('engel listesi') }[s.macfilter] || '') }]"
        @changed="reload" />
      <CrudList v-if="tab === 'radios'" config="wireless" type="wifi-device" noun="radyo" :sections="data.sections" :fields="radioFields" :can-add="false" :can-delete="false" wide
        :columns="[{ label: $t('Radyo'), value: (s) => s['.name'] }, { label: $t('Bant'), value: (s) => bandLabel(s.band) }, { label: $t('Kanal'), value: (s) => s.channel || 'auto' },
                   { label: $t('Genişlik'), value: (s) => s.htmode }, { label: $t('Güç'), value: (s) => (s.txpower ? s.txpower + ' dBm' : $t('en yüksek')) }, { label: $t('Ülke'), value: (s) => s.country }]"
        @changed="reload" />
      <div v-if="tab === 'client'" class="panel">
        <p class="muted" style="margin-top:0">{{ $t('Yönlendiriciyi başka bir Wi-Fi ağına istemci olarak bağlar (WISP / repeater). Bağlantı') }} <b>wwan</b> {{ $t('arabirimi olarak WAN bölgesine eklenir. Bağlantı kurulamazsa 90 sn sonra ayarlar geri alınır.') }}</p>
        <div class="row wrap" style="gap:10px">
          <button v-for="r in radios" :key="r['.name']" class="btn btn-soft" @click="startScan(r['.name'])"><Radar />{{ bandLabel(r.band) }} {{ $t('ağlarını tara') }}</button>
        </div>
      </div>
    </template>
  </Busy>
  <Modal v-if="join" :title="join.pick ? $t('{0} ağına bağlan', join.pick.ssid) : $t('Çevredeki ağlar')" wide @close="join = null">
    <div v-if="join.busy" class="loading"><span class="spin" />{{ $t('Taranıyor…') }}</div>
    <div v-else-if="!join.pick" class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th>{{ $t('Ağ') }}</th><th>{{ $t('Sinyal') }}</th><th>{{ $t('Kanal') }}</th><th>{{ $t('Güvenlik') }}</th><th></th></tr></thead>
        <tbody>
          <tr v-for="n in join.list" :key="n.bssid">
            <td><b>{{ n.ssid }}</b><div class="small muted mono">{{ n.bssid }}</div></td>
            <td><Signal :dbm="n.signal" /> {{ n.signal }} dBm</td><td>{{ n.channel }}</td><td class="small">{{ n.enc }}</td>
            <td class="act"><button class="btn btn-soft btn-sm" @click="pick(n)">{{ $t('Seç') }}</button></td>
          </tr>
          <tr v-if="!join.list.length"><td colspan="5" class="empty">{{ $t('Ağ bulunamadı') }}</td></tr>
        </tbody>
      </table>
    </div>
    <form v-else class="form" @submit.prevent="doJoin">
      <Field :label="$t('Güvenlik')"><select class="inp" v-model="join.encryption"><option v-for="e in ENC" :key="e[0]" :value="e[0]">{{ e[1] }}</option></select></Field>
      <Field v-if="needKey(join)" :label="$t('Parola')"><PassInput v-model="join.key" /></Field>
    </form>
    <template #footer v-if="join.pick">
      <button class="btn btn-ghost" @click="join.pick = null">{{ $t('Geri') }}</button>
      <button class="btn btn-primary" :disabled="joining" @click="doJoin"><span v-if="joining" class="spin" />{{ $t('Bağlan') }}</button>
    </template>
  </Modal>
</template>
