<script setup>
import { t as $t } from '../lib/i18n';
import { COUNTRIES } from '../lib/countries';
import { computed, ref } from 'vue';
import { Save, Radar, Wifi } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr } from '../lib/store';
import { useLoad, bandLabel } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';
import PassInput from '../ui/PassInput.vue';
import Modal from '../ui/Modal.vue';
import Signal from '../ui/Signal.vue';
import { ENC } from '../lib/wifi';

const CH = {
  '2g': Array.from({ length: 13 }, (_, i) => i + 1),
  '5g': [36, 40, 44, 48, 52, 56, 60, 64, 100, 104, 108, 112, 116, 120, 124, 128, 132, 136, 140, 149, 153, 157, 161, 165],
  '6g': Array.from({ length: 59 }, (_, i) => 1 + i * 4),
};
const TX = ['', '5', '10', '13', '15', '17', '18', '20', '21', '22', '23', '24', '25', '26', '27'];

const forms = ref({}), busy = ref('');
const { data, loading, error, reload } = useLoad(async () => {
  const d = await hx('wifi_get');
  for (const r of d.radios) {
    const ap = r.ifaces.find((i) => i.mode === 'ap' && !i.guest) || {};
    forms.value[r.name] = { enabled: !r.disabled, ssid: ap.ssid || '', encryption: ap.encryption || 'sae-mixed', key: ap.key || '',
      hidden: !!ap.hidden, channel: String(r.channel || 'auto'), htmode: r.htmode, txpower: String(r.txpower || ''), country: r.country || '' };
  }
  return d;
});

function widths(r) {
  const fam = (r.htmode.match(/^(EHT|HE|VHT|HT)/) || ['HE'])[0];
  const w = r.band === '2g' ? [20, 40] : r.band === '6g' ? [20, 40, 80, 160, 320] : [20, 40, 80, 160];
  return w.filter((x) => fam === 'EHT' || x < 320).filter((x) => !(fam === 'HT' && x > 40)).map((x) => `${fam}${x}`);
}

async function save(r) {
  busy.value = r.name;
  const f = forms.value[r.name];
  try {
    await hx('wifi_set', { radio: r.name, disabled: !f.enabled, ssid: f.ssid, encryption: f.encryption,
      key: f.encryption === 'none' ? '' : f.key, hidden: f.hidden, channel: f.channel, htmode: f.htmode, txpower: f.txpower,
      ...(f.country ? { country: f.country } : {}) });
    toast($t('{0} kaydedildi. Kablosuz ağ birkaç saniye kopacak.', bandLabel(r.band)));
    setTimeout(reload, 5000);
  } catch (e) { toastErr(e); } finally { busy.value = ''; }
}

// kanal taraması + en boş kanal önerisi
const scan = ref(null);
async function doScan(r) {
  scan.value = { radio: r, busy: true, list: [] };
  try { scan.value.list = (await hx('wifi_scan', { radio: r.name }, { timeout: 30000 })).results.sort((a, b) => b.signal - a.signal); }
  catch (e) { toastErr(e); scan.value = null; return; }
  scan.value.busy = false;
}
const best = computed(() => {
  if (!scan.value || scan.value.busy) return null;
  const chans = scan.value.radio.band === '2g' ? [1, 6, 11] : CH[scan.value.radio.band] || [];
  const load = (c) => scan.value.list.reduce((a, n) => {
    const d = Math.abs(n.channel - c);
    const overlap = scan.value.radio.band === '2g' ? d < 5 : d === 0;
    return a + (overlap ? Math.max(1, 100 + n.signal) : 0);
  }, 0);
  return chans.map((c) => ({ c, l: load(c) })).sort((a, b) => a.l - b.l)[0]?.c;
});
function useBest() { forms.value[scan.value.radio.name].channel = String(best.value); scan.value = null; toast($t('Kanal seçildi, kaydetmeyi unutmayın')); }
</script>

<template>
  <div class="page-head"><div><h1>Wi-Fi</h1><p>{{ $t('Her bant ayrı ayarlanır. Kaydedince o bant kısa süre yeniden başlar.') }}</p></div></div>
  <Busy :loading="loading" :error="error">
    <div class="grid g2" style="align-items:start">
      <form v-for="r in data.radios" :key="r.name" class="panel" @submit.prevent="save(r)">
        <div class="panel-h">
          <span class="ico"><Wifi /></span>
          <div><h2>{{ bandLabel(r.band) }}</h2><div class="small muted">{{ r.name }} · <span v-if="r.live">{{ $t('şu an kanal') }} {{ r.live.channel }}, {{ r.live.txpower }} dBm</span><span v-else>{{ r.up ? $t('açık') : $t('kapalı') }}</span></div></div>
          <div class="right"><Toggle v-model="forms[r.name].enabled" :label="$t('Bandı aç/kapat')" /></div>
        </div>
        <div class="form" :style="!forms[r.name].enabled ? 'opacity:.55' : ''">
          <Field :label="$t('Ağ adı (SSID)')" help-key="wireless.wifi-iface.ssid"><input class="inp" v-model="forms[r.name].ssid" maxlength="32" /></Field>
          <Field :label="$t('Güvenlik')" help-key="wireless.wifi-iface.encryption"><select class="inp" v-model="forms[r.name].encryption"><option v-for="e in ENC" :key="e[0]" :value="e[0]">{{ e[1] }}</option></select></Field>
          <Field :label="$t('Şifre')" help-key="wireless.wifi-iface.key" v-if="forms[r.name].encryption !== 'none'" :hint="$t('8–63 karakter')"><PassInput v-model="forms[r.name].key" /></Field>
          <Field :label="$t('Ağı gizle')" help-key="wireless.wifi-iface.hidden"><Toggle v-model="forms[r.name].hidden" :label="$t('Gizle')" /></Field>
          <Field :label="$t('Kanal')" :uci="`wireless.${r.name}.channel`" help-key="wireless.wifi-device.channel">
            <div class="row">
              <select class="inp" v-model="forms[r.name].channel"><option value="auto">{{ $t('Otomatik') }}</option><option v-for="c in CH[r.band] || []" :key="c" :value="String(c)">{{ c }}</option></select>
              <button type="button" class="btn btn-ghost" @click="doScan(r)" :title="$t('Çevredeki ağları tara')"><Radar />{{ $t('Tara') }}</button>
            </div>
          </Field>
          <Field :label="$t('Kanal genişliği')" :uci="`wireless.${r.name}.htmode`" help-key="wireless.wifi-device.htmode" :hint="$t('Geniş kanal daha hızlı, dar kanal daha kararlı ve uzun menzilli')">
            <select class="inp" v-model="forms[r.name].htmode"><option v-for="w in widths(r)" :key="w" :value="w">{{ w.replace(/[A-Z]+/, '') }} MHz ({{ w }})</option></select>
          </Field>
          <Field :label="$t('Verici gücü')" :uci="`wireless.${r.name}.txpower`" help-key="wireless.wifi-device.txpower" :hint="$t('Düşürmek enerji tasarrufu sağlar, menzil azalır')">
            <select class="inp" v-model="forms[r.name].txpower"><option v-for="t in TX" :key="t" :value="t">{{ t ? t + ' dBm' : $t('Otomatik (en yüksek)') }}</option></select>
          </Field>
          <Field :label="$t('Ülke')" :uci="`wireless.${r.name}.country`" help-key="wireless.wifi-device.country" :hint="$t('Kanal ve güç sınırlarını belirler')"><select class="inp" v-model="forms[r.name].country"><option value="">{{ $t('Sürücü varsayılanı') }}</option><option v-for="c in COUNTRIES" :key="c[0]" :value="c[0]">{{ c[1] }}</option><option v-if="forms[r.name].country && !COUNTRIES.some((c) => c[0] === forms[r.name].country)" :value="forms[r.name].country">{{ forms[r.name].country }}</option></select></Field>
        </div>
        <div class="actions"><button class="btn btn-primary" :disabled="busy === r.name"><span v-if="busy === r.name" class="spin" /><Save v-else />{{ $t('Kaydet') }}</button></div>
      </form>
    </div>
  </Busy>
  <Modal v-if="scan" :title="$t('Çevredeki ağlar · {0}', bandLabel(scan.radio.band))" wide @close="scan = null">
    <div v-if="scan.busy" class="loading"><span class="spin" />{{ $t('Taranıyor… (birkaç saniye)') }}</div>
    <template v-else>
      <div class="note ok" v-if="best" style="margin-bottom:12px"><div>{{ $t('En az kalabalık kanal:') }} <b>{{ best }}</b></div><button class="btn btn-primary btn-sm right" @click="useBest">{{ $t('Bu kanalı kullan') }}</button></div>
      <div class="tbl-wrap">
        <table class="tbl"><thead><tr><th>{{ $t('Ağ') }}</th><th>{{ $t('Kanal') }}</th><th>{{ $t('Sinyal') }}</th><th>{{ $t('Güvenlik') }}</th></tr></thead>
          <tbody>
            <tr v-for="n in scan.list" :key="n.bssid"><td><b>{{ n.ssid || $t('(gizli)') }}</b><div class="mono small muted">{{ n.bssid }}</div></td><td>{{ n.channel }}</td><td class="nowrap"><Signal :dbm="n.signal" /> {{ n.signal }} dBm</td><td class="small">{{ n.enc }}</td></tr>
            <tr v-if="!scan.list.length"><td colspan="4" class="empty">{{ $t('Ağ bulunamadı') }}</td></tr>
          </tbody>
        </table>
      </div>
    </template>
  </Modal>
</template>
