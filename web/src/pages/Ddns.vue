<script setup>
// Dinamik DNS (ddns-scripts): değişen WAN IP'sini alan adına yazar.
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { ScrollText } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { getCfg } from '../lib/cfg';
import { toastErr } from '../lib/store';
import { useLoad, usePoll, duration } from '../lib/util';
import { BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Modal from '../ui/Modal.vue';
import CrudList from '../ui/CrudList.vue';

const { data, loading, error, reload } = useLoad(async () => {
  const [c, s, l] = await Promise.all([getCfg('ddns'), hx('ddns_status'), hx('iface_list')]);
  return { sections: c.sections, providers: s.providers, ifaces: (l.interfaces || []).map((i) => i.name) };
});
const st = ref(null);
usePoll(async () => { st.value = await hx('ddns_status'); }, 10000);
const stOf = (n) => (st.value?.services || []).find((x) => x.name === n);
const ago = (t) => (t ? $t('{0} önce', duration(Math.max(0, Math.floor(Date.now() / 1000) - t))) : '—');

const UNIT = o(['minutes', $t('dakika')], ['hours', $t('saat')], ['days', $t('gün')]);
const fields = computed(() => [
  BOOLDEF('enabled', $t('Açık'), true),
  { key: 'service_name', label: $t('Sağlayıcı'), datalist: () => data.value?.providers || [], placeholder: 'duckdns.org', hint: $t('Listede yoksa "Güncelleme adresi" alanını kullanın') },
  { key: 'update_url', label: $t('Güncelleme adresi'), placeholder: 'https://…[IP]…', show: (v) => !v.service_name, hint: $t('Özel sağlayıcı: [USERNAME] [PASSWORD] [DOMAIN] [IP] yer tutucuları') },
  { key: 'lookup_host', label: $t('Alan adı (tam)'), placeholder: 'evim.duckdns.org', hint: $t('Kayıtlı IP\'yi kontrol etmek için sorgulanan ad') },
  { key: 'domain', label: $t('Sağlayıcıdaki alan adı'), placeholder: 'evim', hint: $t('Sağlayıcıya göre değişir; çoğunda tam alan adı') },
  { key: 'username', label: $t('Kullanıcı adı'), placeholder: $t('Gerekmiyorsa NA') },
  { key: 'password', label: $t('Parola / token'), type: 'password' },
  BOOLDEF('use_ipv6', $t('IPv6 adresi güncelle')),
  { key: 'ip_source', label: $t('IP adresi nereden alınsın'), type: 'select', options: o(['network', $t('Ağ arayüzünden')], ['web', $t('Web sitesinden (CGNAT arkasında)')], ['interface', $t('Cihazdan')]) },
  { key: 'ip_network', label: $t('Ağ arayüzü'), datalist: () => data.value?.ifaces || [], placeholder: 'wan', show: (v) => !v.ip_source || v.ip_source === 'network' },
  { key: 'ip_url', label: $t('IP öğrenme adresi'), placeholder: 'http://checkip.dyndns.com', show: (v) => v.ip_source === 'web' },
  { key: 'ip_interface', label: $t('Cihaz'), placeholder: 'eth1', show: (v) => v.ip_source === 'interface' },
  { key: 'interface', label: $t('Olay arayüzü'), datalist: () => data.value?.ifaces || [], placeholder: 'wan', hint: $t('Bu arayüz bağlanınca güncelleme başlar') },
  BOOLDEF('use_https', $t('HTTPS kullan')),
  { key: 'check_interval', label: $t('Kontrol aralığı'), type: 'number', min: 1, placeholder: '10' },
  { key: 'check_unit', label: $t('Kontrol birimi'), type: 'select', options: UNIT },
  { key: 'force_interval', label: $t('Zorunlu güncelleme aralığı'), type: 'number', min: 0, placeholder: '72', hint: $t('IP değişmese de bu sürede bir güncellenir; 0 = yalnız açılışta') },
  { key: 'force_unit', label: $t('Zorunlu güncelleme birimi'), type: 'select', options: UNIT },
]);

const log = ref(null);
async function openLog(s) {
  try { log.value = { name: s['.name'], lines: (await hx('ddns_log', { name: s['.name'] })).lines }; } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Dinamik DNS') }}</h1><p>{{ $t('Değişen internet IP adresinizi bir alan adına bağlar (ör. evim.duckdns.org).') }}</p></div></div>
  <Busy :loading="loading && !data" :error="error">
    <CrudList v-if="data" config="ddns" type="service" named :noun="$t('DDNS kaydı')" :title="$t('Kayıtlar')" :sections="data.sections" :fields="fields" wide toggle="enabled"
      :defaults="{ enabled: '1', ip_source: 'network', ip_network: 'wan', interface: 'wan', use_https: '1', check_interval: '10', check_unit: 'minutes', force_interval: '72', force_unit: 'hours' }"
      :columns="[{ label: $t('Ad'), value: (s) => s['.name'] }, { label: $t('Sağlayıcı'), value: (s) => s.service_name || $t('özel') },
                 { label: $t('Alan adı'), value: (s) => s.lookup_host },
                 { label: $t('Kayıtlı IP'), value: (s) => stOf(s['.name'])?.ip, mono: true },
                 { label: $t('Son güncelleme'), value: (s) => ago(stOf(s['.name'])?.updated) }]" @changed="reload">
      <template #actions="{ s }">
        <button class="ibtn" :aria-label="$t('Günlük') + ' ' + s['.name']" :title="$t('Günlük')" @click="openLog(s)"><ScrollText /></button>
      </template>
    </CrudList>
  </Busy>
  <Modal v-if="log" :title="$t('Günlük: {0}', log.name)" wide @close="log = null">
    <pre class="mono small logbox">{{ log.lines.join('\n') || $t('Günlük boş') }}</pre>
  </Modal>
</template>

<style scoped>
.logbox { max-height: 60vh; overflow: auto; margin: 0; white-space: pre-wrap; background: var(--muted); padding: 12px; border-radius: 6px; }
</style>
