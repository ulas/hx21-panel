<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref, watch } from 'vue';
import { getCfg, byType, toForm, fromForm, saveSection, asList } from '../lib/cfg';
import { toastErr } from '../lib/store';
import { useLoad } from '../lib/util';
import { FWPOL, FAMILY, BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';

const tab = ref('zones');
const { data, loading, error, reload } = useLoad(async () => {
  const [f, n] = await Promise.all([getCfg('firewall'), getCfg('network')]);
  return { sections: f.sections, nets: byType(n.sections, 'interface').map((s) => s['.name']).filter((x) => x !== 'loopback') };
});
const zones = computed(() => byType(data.value?.sections, 'zone').map((z) => z.name).filter(Boolean));
const zoneOpts = (any) => () => [...(any ? [['', $t('Cihazın kendisi (giriş/çıkış)')], ['*', $t('Herhangi bir bölge')]] : []), ...zones.value.map((z) => [z, z])];
const PROTOS = o(['tcp', 'TCP'], ['udp', 'UDP'], ['icmp', 'ICMP'], ['icmpv6', 'ICMPv6'], ['igmp', 'IGMP'], ['esp', 'ESP'], ['gre', 'GRE'], ['all', $t('Tümü')]);
const list = (x) => asList(x).join(' ');

// Genel
const defFields = [
  { key: 'input', label: $t('Giriş'), type: 'select', options: FWPOL },
  { key: 'output', label: $t('Çıkış'), type: 'select', options: FWPOL },
  { key: 'forward', label: $t('Yönlendirme'), type: 'select', options: FWPOL },
  BOOLDEF('synflood_protect', $t('SYN-flood koruması'), true),
  BOOLDEF('drop_invalid', $t('Geçersiz paketleri düşür')),
  BOOLDEF('flow_offloading', $t('Yazılım akış hızlandırma (flow offload)')),
  BOOLDEF('flow_offloading_hw', $t('Donanım akış hızlandırma'), false, { show: (v) => v.flow_offloading, hint: $t('Yalnız destekleyen yongalarda (MediaTek vb.)') }),
];
const defModel = ref(null), defSec = ref(''), saving = ref(false);
watch(data, (d) => {
  const s = byType(d?.sections, 'defaults')[0];
  defSec.value = s?.['.name'] || '';
  defModel.value = toForm(defFields, s || {});
});
async function saveDefaults() {
  saving.value = true;
  try { await saveSection('firewall', { section: defSec.value, type: 'defaults', values: fromForm(defFields, defModel.value) }); reload(); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}

const zoneFields = computed(() => [
  { key: 'name', label: $t('Ad'), placeholder: $t('ör. iot') },
  { key: 'network', label: $t('Ağlar'), type: 'multi', options: () => (data.value?.nets || []).map((n) => [n, n]) },
  { key: 'input', label: $t('Giriş'), type: 'select', options: FWPOL },
  { key: 'output', label: $t('Çıkış'), type: 'select', options: FWPOL },
  { key: 'forward', label: $t('Bölge içi yönlendirme'), type: 'select', options: FWPOL },
  BOOLDEF('masq', $t('Maskeleme (NAT)')),
  BOOLDEF('masq6', $t('IPv6 maskeleme')),
  BOOLDEF('mtu_fix', $t('MSS sabitleme')),
  { key: 'family', label: $t('Aile'), type: 'select', options: FAMILY },
  BOOLDEF('log', $t('Reddedilenleri günlüğe yaz')),
]);
const fwdFields = computed(() => [
  { key: 'src', label: $t('Kaynak bölge'), type: 'select', options: zoneOpts(false) },
  { key: 'dest', label: $t('Hedef bölge'), type: 'select', options: zoneOpts(false) },
  { key: 'family', label: $t('Aile'), type: 'select', options: FAMILY },
]);
const ruleFields = computed(() => [
  { key: 'name', label: $t('Ad') },
  { key: 'src', label: $t('Kaynak bölge'), type: 'select', options: zoneOpts(true) },
  { key: 'src_ip', label: $t('Kaynak IP'), type: 'list', placeholder: '192.168.1.0/24' },
  { key: 'src_mac', label: $t('Kaynak MAC'), type: 'list' },
  { key: 'src_port', label: $t('Kaynak port'), placeholder: '1024-65535' },
  { key: 'dest', label: $t('Hedef bölge'), type: 'select', options: zoneOpts(true) },
  { key: 'dest_ip', label: $t('Hedef IP'), type: 'list' },
  { key: 'dest_port', label: $t('Hedef port'), placeholder: $t('22 ya da 8000-8100') },
  { key: 'proto', label: $t('Protokol'), type: 'multi', options: PROTOS },
  { key: 'icmp_type', label: $t('ICMP türü'), type: 'list', placeholder: 'echo-request', show: (v) => (v.proto || []).some((p) => p.startsWith('icmp')) },
  { key: 'family', label: $t('Aile'), type: 'select', options: FAMILY },
  { key: 'target', label: $t('Eylem'), type: 'select', options: o(['ACCEPT', $t('Kabul et')], ['REJECT', $t('Reddet')], ['DROP', $t('Düşür')], ['NOTRACK', $t('İzleme (NOTRACK)')]) },
  { key: 'limit', label: $t('Hız sınırı'), placeholder: '10/second' },
]);
const redirFields = computed(() => [
  { key: 'name', label: $t('Ad') },
  { key: 'target', label: $t('Tür'), type: 'select', options: o(['DNAT', $t('Hedef NAT (port yönlendirme)')], ['SNAT', $t('Kaynak NAT')]) },
  { key: 'proto', label: $t('Protokol'), type: 'multi', options: o(['tcp', 'TCP'], ['udp', 'UDP'], ['icmp', 'ICMP']) },
  { key: 'src', label: $t('Dış bölge'), type: 'select', options: zoneOpts(false) },
  { key: 'src_ip', label: $t('İzin verilen dış IP'), type: 'list', placeholder: $t('boş = herkes') },
  { key: 'src_dport', label: $t('Dış port') },
  { key: 'dest', label: $t('İç bölge'), type: 'select', options: zoneOpts(false) },
  { key: 'dest_ip', label: $t('İç IP') },
  { key: 'dest_port', label: $t('İç port') },
  BOOLDEF('reflection', $t('NAT yansıtma (içeriden dış IP ile erişim)'), true),
]);
const natFields = computed(() => [
  { key: 'name', label: $t('Ad') },
  { key: 'src', label: $t('Çıkış bölgesi'), type: 'select', options: zoneOpts(false) },
  { key: 'family', label: $t('Aile'), type: 'select', options: FAMILY },
  { key: 'proto', label: $t('Protokol'), type: 'multi', options: o(['tcp', 'TCP'], ['udp', 'UDP'], ['all', $t('Tümü')]) },
  { key: 'src_ip', label: $t('Kaynak IP'), type: 'list' },
  { key: 'dest_ip', label: $t('Hedef IP'), type: 'list' },
  { key: 'dest_port', label: $t('Hedef port') },
  { key: 'target', label: $t('Eylem'), type: 'select', options: o(['MASQUERADE', $t('Maskele')], ['SNAT', $t('Kaynak adresi değiştir (SNAT)')], ['ACCEPT', $t('NAT yapma')]) },
  { key: 'snat_ip', label: $t('Yeni kaynak IP'), show: (v) => v.target === 'SNAT' },
  { key: 'snat_port', label: $t('Yeni kaynak port'), show: (v) => v.target === 'SNAT' },
]);
const zname = (x) => (x === '*' ? 'herhangi' : x || 'cihaz');
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Güvenlik Duvarı') }}</h1><p>{{ $t('Bölgeler, kurallar, port yönlendirme ve NAT (fw4/nftables).') }}</p></div></div>
  <Tabs v-model="tab" :tabs="[['zones', $t('Bölgeler')], ['general', $t('Genel')], ['rules', $t('Trafik kuralları')], ['redirects', $t('Port yönlendirme')], ['nat', $t('NAT kuralları')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <div v-if="tab === 'general' && defModel" class="panel"><div class="panel-h"><h2>{{ $t('Genel') }}</h2></div>
        <SchemaForm :fields="defFields" :model="defModel" :uci="['firewall', 'defaults', defSec]" />
        <div class="row" style="margin-top:16px"><button class="btn btn-primary right" :disabled="saving" @click="saveDefaults"><span v-if="saving" class="spin" />{{ $t('Kaydet') }}</button></div>
      </div>
      <div v-if="tab === 'zones'" class="stack" style="gap:28px">
        <CrudList config="firewall" type="zone" :noun="$t('bölge')" :title="$t('Bölgeler')" :sections="data.sections" :fields="zoneFields" wide
          :columns="[{ label: $t('Bölge'), value: (s) => s.name }, { label: $t('Ağlar'), value: (s) => list(s.network) }, { label: $t('Giriş'), value: (s) => s.input },
                     { label: $t('Çıkış'), value: (s) => s.output }, { label: $t('İç yönl.'), value: (s) => s.forward }, { label: 'NAT', value: (s) => (s.masq === '1' ? 'evet' : $t('hayır')) }]" @changed="reload" />
        <CrudList config="firewall" type="forwarding" :noun="$t('bölgeler arası izin')" :title="$t('Bölgeler arası yönlendirme')" :sections="data.sections" :fields="fwdFields"
          :columns="[{ label: $t('Kaynak'), value: (s) => s.src }, { label: $t('Hedef'), value: (s) => s.dest }, { label: $t('Aile'), value: (s) => s.family || $t('tümü') }]"
          toggle="enabled" @changed="reload" />
      </div>
      <CrudList v-if="tab === 'rules'" config="firewall" type="rule" noun="kural" :sections="data.sections" :fields="ruleFields" movable wide
        toggle="enabled" :defaults="{ target: 'ACCEPT', src: 'wan', proto: ['tcp', 'udp'] }"
        :columns="[{ label: $t('Ad'), value: (s) => s.name || s['.name'] }, { label: $t('Kaynak'), value: (s) => zname(s.src) + (s.src_ip ? ' ' + list(s.src_ip) : ''), small: true },
                   { label: $t('Hedef'), value: (s) => zname(s.dest) + (s.dest_ip ? ' ' + list(s.dest_ip) : '') + (s.dest_port ? ' :' + s.dest_port : ''), small: true },
                   { label: $t('Protokol'), value: (s) => list(s.proto) || 'tcp udp', small: true }, { label: $t('Eylem'), value: (s) => s.target }]" @changed="reload" />
      <CrudList v-if="tab === 'redirects'" config="firewall" type="redirect" :noun="$t('yönlendirme')" :sections="data.sections" :fields="redirFields" movable wide
        toggle="enabled" :defaults="{ target: 'DNAT', src: 'wan', dest: 'lan', proto: ['tcp', 'udp'] }"
        :columns="[{ label: $t('Ad'), value: (s) => s.name || s['.name'] }, { label: $t('Dış'), value: (s) => zname(s.src) + (s.src_dport ? ' :' + s.src_dport : ''), small: true },
                   { label: $t('İç'), value: (s) => (s.dest_ip || '') + (s.dest_port ? ':' + s.dest_port : ''), mono: true, small: true },
                   { label: $t('Protokol'), value: (s) => list(s.proto) || 'tcp udp', small: true }]" @changed="reload" />
      <CrudList v-if="tab === 'nat'" config="firewall" type="nat" :noun="$t('NAT kuralı')" :sections="data.sections" :fields="natFields" movable wide
        toggle="enabled" :defaults="{ target: 'MASQUERADE', src: 'wan', proto: ['all'] }"
        :columns="[{ label: $t('Ad'), value: (s) => s.name || s['.name'] }, { label: $t('Bölge'), value: (s) => s.src }, { label: $t('Kaynak'), value: (s) => list(s.src_ip), small: true },
                   { label: $t('Eylem'), value: (s) => s.target + (s.snat_ip ? ' → ' + s.snat_ip : '') }]" @changed="reload" />
    </template>
  </Busy>
</template>
