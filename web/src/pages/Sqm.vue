<script setup>
import { t as $t } from '../lib/i18n';
import { computed } from 'vue';
import { hx } from '../lib/api';
import { getCfg } from '../lib/cfg';
import { useLoad } from '../lib/util';
import { BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import CrudList from '../ui/CrudList.vue';

const { data, loading, error, reload } = useLoad(async () => {
  const [s, l] = await Promise.all([getCfg('sqm'), hx('iface_list')]);
  return { sections: s.sections, devs: l.devices.map((d) => d.name) };
});
const kbit = (v) => (v ? (Number(v) >= 1000 ? (Number(v) / 1000).toLocaleString('tr-TR') + ' Mbit/sn' : v + ' kbit/sn') : $t('sınırsız'));
const fields = computed(() => [
  BOOLDEF('enabled', $t('Açık')),
  { key: 'interface', label: $t('Cihaz'), datalist: () => data.value?.devs || [], placeholder: $t('ör. wan, eth1, pppoe-wan'), hint: $t('Genellikle WAN cihazı') },
  { key: 'download', label: $t('İndirme (kbit/sn)'), type: 'number', min: 0, hint: 'Ölçülen hızın %85-95\'i; 0 = şekillendirme yok' },
  { key: 'upload', label: $t('Yükleme (kbit/sn)'), type: 'number', min: 0 },
  { key: 'qdisc', label: $t('Kuyruk disiplini'), type: 'select', options: o(['cake', $t('cake (önerilir)')], ['fq_codel', 'fq_codel']) },
  { key: 'script', label: $t('Betik'), type: 'select', options: o(['piece_of_cake.qos', $t('piece_of_cake (tek katman)')], ['layer_cake.qos', $t('layer_cake (DSCP sınıfları)')], ['simple.qos', 'simple'], ['simplest.qos', 'simplest'], ['simplest_tbf.qos', 'simplest_tbf']) },
  { key: 'linklayer', label: $t('Bağlantı katmanı'), type: 'select', options: o(['none', $t('Yok / varsayılan')], ['ethernet', $t('Ethernet (VDSL, fiber)')], ['atm', 'ATM (ADSL)']) },
  { key: 'overhead', label: $t('Başlık payı (bayt)'), type: 'number', min: -64, max: 256, show: (v) => v.linklayer && v.linklayer !== 'none', hint: $t('VDSL2 PTM için 34, PPPoE ile 42') },
  { key: 'ingress_ecn', label: $t('Giriş ECN'), type: 'select', options: o(['', $t('Varsayılan')], 'ECN', 'NOECN') },
  { key: 'egress_ecn', label: $t('Çıkış ECN'), type: 'select', options: o(['', $t('Varsayılan')], 'ECN', 'NOECN') },
  BOOLDEF('debug_logging', $t('Ayrıntılı günlük')),
]);
</script>

<template>
  <div class="page-head"><div><h1>SQM / QoS</h1><p>{{ $t('Kuyruk yönetimiyle gecikme ve tamponlama (bufferbloat) azaltma.') }}</p></div></div>
  <Busy :loading="loading && !data" :error="error">
    <CrudList v-if="data" config="sqm" type="queue" :noun="$t('SQM kuyruğu')" :sections="data.sections" :fields="fields" wide toggle="enabled"
      :defaults="{ enabled: '1', qdisc: 'cake', script: 'piece_of_cake.qos', linklayer: 'none' }"
      :columns="[{ label: $t('Cihaz'), value: (s) => s.interface }, { label: $t('İndirme'), value: (s) => kbit(s.download) }, { label: $t('Yükleme'), value: (s) => kbit(s.upload) },
                 { label: $t('Kuyruk'), value: (s) => `${s.qdisc || 'cake'} / ${(s.script || '').replace('.qos', '')}` }]" @changed="reload" />
  </Busy>
</template>
