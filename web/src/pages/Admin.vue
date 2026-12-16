<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref, watch } from 'vue';
import { hx } from '../lib/api';
import { getCfg, byType, toForm, fromForm, saveSection } from '../lib/cfg';
import { toastErr, app } from '../lib/store';
import { useLoad } from '../lib/util';
import { BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';
import FileEditor from '../ui/FileEditor.vue';

const tab = ref('ssh');
const tabs = computed(() => [['ssh', 'SSH'], ['keys', $t('SSH anahtarları')], ...(app.caps?.https ? [['https', 'HTTPS']] : []), ...(app.caps?.leds ? [['leds', 'LED']] : [])]);
const { data, loading, error, reload } = useLoad(async () => {
  const [d, u, s, n, l] = await Promise.all([getCfg('dropbear'), getCfg('uhttpd'), getCfg('system'), getCfg('network'), app.caps?.leds ? hx('leds_info') : { leds: [] }]);
  return { dropbear: d.sections, uhttpd: u.sections, system: s.sections, ifs: byType(n.sections, 'interface').map((x) => x['.name']), leds: l.leds };
});
const onoff = o(['on', $t('Açık')], ['off', $t('Kapalı')]);
const sshFields = computed(() => [
  BOOLDEF('enable', $t('SSH sunucusu açık'), true),
  { key: 'Port', label: 'Port', type: 'number', min: 1, max: 65535, placeholder: '22' },
  { key: 'Interface', label: $t('Yalnız bu arabirimde dinle'), type: 'select', options: () => [['', $t('Tüm arabirimler')], ...(data.value?.ifs || []).map((x) => [x, x])] },
  { key: 'PasswordAuth', label: $t('Parola ile giriş'), type: 'select', options: onoff },
  { key: 'RootPasswordAuth', label: $t('root parola ile giriş'), type: 'select', options: onoff },
  { key: 'GatewayPorts', label: $t('Ağ geçidi portları'), type: 'select', options: o(['off', $t('Kapalı')], ['on', $t('Açık')]) },
]);
const httpsFields = [BOOLDEF('redirect_https', $t('HTTP isteklerini HTTPS\'e yönlendir')), BOOLDEF('rfc1918_filter', $t('Dışarıdan özel IP\'lere istekleri engelle'), true)];
const hModel = ref(null), hSec = ref(''), saving = ref(false);
watch(data, (d) => { const s = byType(d?.uhttpd, 'uhttpd')[0]; hSec.value = s?.['.name'] || 'main'; hModel.value = toForm(httpsFields, s || {}); });
async function saveHttps() {
  saving.value = true;
  try { await saveSection('uhttpd', { section: hSec.value, type: 'uhttpd', values: fromForm(httpsFields, hModel.value) }); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}
const ledFields = computed(() => {
  const leds = data.value?.leds || [];
  const trig = (v) => leds.find((l) => l.name === v.sysfs)?.triggers || ['none', 'default-on', 'timer', 'heartbeat', 'netdev'];
  return [
    { key: 'name', label: $t('Ad') },
    { key: 'sysfs', label: 'LED', type: 'select', options: () => leds.map((l) => [l.name, l.name]) },
    { key: 'trigger', label: $t('Tetikleyici'), type: 'select', options: (v) => trig(v).map((t) => [t, t]) },
    BOOLDEF('default', $t('Varsayılan durumu açık')),
    { key: 'dev', label: $t('Ağ cihazı'), placeholder: 'eth1', show: (v) => v.trigger === 'netdev' },
    { key: 'mode', label: $t('Yanma koşulu'), type: 'multi', options: o(['link', $t('Bağlantı')], ['tx', $t('Gönderim')], ['rx', $t('Alım')]), show: (v) => v.trigger === 'netdev' },
    { key: 'delayon', label: $t('Açık süre (ms)'), type: 'number', min: 0, show: (v) => v.trigger === 'timer' },
    { key: 'delayoff', label: $t('Kapalı süre (ms)'), type: 'number', min: 0, show: (v) => v.trigger === 'timer' },
  ];
});
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Yönetim') }}</h1><p>{{ $t('SSH erişimi, anahtarlar, HTTPS ve LED davranışları.') }}</p></div></div>
  <Tabs v-model="tab" :tabs="tabs" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <CrudList v-if="tab === 'ssh'" config="dropbear" type="dropbear" :noun="$t('SSH sunucusu')" :sections="data.dropbear" :fields="sshFields" wide
        :defaults="{ enable: '1', Port: '22', PasswordAuth: 'on', RootPasswordAuth: 'on' }"
        :columns="[{ label: 'Port', value: (s) => s.Port || '22' }, { label: $t('Arabirim'), value: (s) => s.Interface || $t('tümü') }, { label: $t('Parola girişi'), value: (s) => (s.PasswordAuth === 'off' ? $t('kapalı') : $t('açık')) }]"
        toggle="enable" @changed="reload" />
      <FileEditor v-if="tab === 'keys'" name="authkeys" :title="$t('Yetkili SSH anahtarları')" :rows="8"
        :hint="$t('Her satıra bir açık anahtar (ssh-ed25519 AAAA… ad). Anahtarla girişi açtıktan sonra parola girişini kapatabilirsiniz.')" :placeholder="$t('ssh-ed25519 AAAA… kullanici@bilgisayar')" />
      <div v-if="tab === 'https' && hModel" class="panel"><div class="panel-h"><h2>HTTPS</h2></div>
        <SchemaForm :fields="httpsFields" :model="hModel" :uci="['uhttpd', 'uhttpd', hSec]" />
        <p class="note">{{ $t('HTTPS yönlendirmesi açıldığında tarayıcı kendinden imzalı sertifika uyarısı gösterir.') }}</p>
        <div class="row" style="margin-top:16px"><button class="btn btn-primary right" :disabled="saving" @click="saveHttps"><span v-if="saving" class="spin" />{{ $t('Kaydet') }}</button></div>
      </div>
      <CrudList v-if="tab === 'leds'" config="system" type="led" :noun="$t('LED kuralı')" :sections="data.system" :fields="ledFields" wide :defaults="{ trigger: 'none' }"
        :columns="[{ label: $t('Ad'), value: (s) => s.name || s['.name'] }, { label: 'LED', value: (s) => s.sysfs, mono: true, small: true }, { label: $t('Tetikleyici'), value: (s) => s.trigger + (s.dev ? ' (' + s.dev + ')' : '') }]"
        @changed="reload" />
    </template>
  </Busy>
</template>
