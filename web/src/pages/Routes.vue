<script setup>
import { t as $t } from '../lib/i18n';
import { computed } from 'vue';
import { getCfg, byType } from '../lib/cfg';
import { useLoad } from '../lib/util';
import { BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import CrudList from '../ui/CrudList.vue';

const { data, loading, error, reload } = useLoad(async () => (await getCfg('network')).sections);
const ifs = computed(() => byType(data.value, 'interface').map((s) => [s['.name'], s['.name']]));
const TYPES = o(['', $t('unicast (normal)')], 'local', 'broadcast', 'multicast', 'unreachable', 'prohibit', 'blackhole', 'anycast');
const f4 = computed(() => [
  { key: 'interface', label: $t('Arabirim'), type: 'select', options: () => ifs.value },
  { key: 'target', label: $t('Hedef ağ'), placeholder: $t('10.0.0.0/8 ya da 10.0.0.0') },
  { key: 'netmask', label: $t('Ağ maskesi'), placeholder: $t('hedefte / yoksa'), show: (v) => !String(v.target).includes('/') },
  { key: 'gateway', label: $t('Ağ geçidi') },
  { key: 'metric', label: $t('Metrik'), type: 'number', min: 0, max: 9999 },
  { key: 'mtu', label: 'MTU', type: 'number', min: 576, max: 9200 },
  { key: 'table', label: $t('Tablo'), placeholder: 'main' },
  { key: 'type', label: $t('Rota türü'), type: 'select', options: TYPES },
  BOOLDEF('onlink', $t('Ağ geçidi doğrudan bağlı (onlink)')),
]);
const f6 = computed(() => [
  { key: 'interface', label: $t('Arabirim'), type: 'select', options: () => ifs.value },
  { key: 'target', label: $t('Hedef ağ'), placeholder: '2001:db8::/32' },
  { key: 'gateway', label: $t('Ağ geçidi') },
  { key: 'metric', label: $t('Metrik'), type: 'number', min: 0, max: 9999 },
  { key: 'mtu', label: 'MTU', type: 'number', min: 576, max: 9200 },
  { key: 'table', label: $t('Tablo'), placeholder: 'main' },
]);
const cols = [{ label: $t('Hedef'), value: (s) => s.target + (s.netmask ? '/' + s.netmask : ''), mono: true }, { label: $t('Ağ geçidi'), value: (s) => s.gateway, mono: true },
  { label: $t('Arabirim'), value: (s) => s.interface }, { label: $t('Metrik'), value: (s) => s.metric }];
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Statik Rotalar') }}</h1><p>{{ $t('Kalıcı IPv4 ve IPv6 rotaları. Etkin rota tablosu Durum › Tablolar sayfasındadır.') }}</p></div></div>
  <Busy :loading="loading && !data" :error="error">
    <div v-if="data" class="stack" style="gap:28px">
      <CrudList config="network" type="route" :noun="$t('IPv4 rotası')" title="IPv4" :sections="data" :fields="f4" :columns="cols" toggle="disabled" toggle-invert wide @changed="reload" />
      <CrudList config="network" type="route6" :noun="$t('IPv6 rotası')" title="IPv6" :sections="data" :fields="f6" :columns="cols" toggle="disabled" toggle-invert wide @changed="reload" />
    </div>
  </Busy>
</template>
