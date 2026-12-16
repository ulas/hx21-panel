<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref, watch } from 'vue';
import { getCfg, byType, toForm, fromForm, saveSection, asList } from '../lib/cfg';
import { toastErr } from '../lib/store';
import { useLoad } from '../lib/util';
import { BOOLDEF, RA, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';

const tab = ref('general');
const { data, loading, error, reload } = useLoad(async () => {
  const [d, n] = await Promise.all([getCfg('dhcp'), getCfg('network')]);
  return { sections: d.sections, ifs: byType(n.sections, 'interface').map((s) => s['.name']).filter((x) => x !== 'loopback') };
});

const dnsFields = [
  { key: 'domain', label: $t('Yerel alan adı'), placeholder: 'lan' },
  { key: 'local', label: $t('Yerel sunucu'), placeholder: '/lan/', hint: $t('Bu alan adı yalnız yerelden yanıtlanır') },
  { key: 'server', label: $t('DNS yönlendirmeleri'), type: 'list', placeholder: $t('1.1.1.1 ya da /alan.adi/10.0.0.1'), hint: 'Üst DNS sunucuları; /alan/ip biçimi koşullu yönlendirmedir' },
  { key: 'address', label: $t('Sabit adres yanıtları'), type: 'list', placeholder: '/router.lan/192.168.1.1' },
  BOOLDEF('noresolv', $t('resolv.conf\'u yoksay (yalnız yukarıdaki sunucular)')),
  BOOLDEF('strictorder', $t('Sunucuları sırayla sor')),
  BOOLDEF('allservers', $t('Tüm sunuculara aynı anda sor')),
  BOOLDEF('domainneeded', $t('Alan adı olmayan sorguları dışarı gönderme'), true),
  BOOLDEF('boguspriv', $t('Özel IP ters sorgularını dışarı gönderme'), true),
  BOOLDEF('rebind_protection', $t('DNS rebind koruması'), true),
  BOOLDEF('rebind_localhost', $t('localhost\'a rebind izni'), true, { show: (v) => v.rebind_protection }),
  { key: 'rebind_domain', label: $t('Rebind izinli alanlar'), type: 'list', show: (v) => v.rebind_protection },
  BOOLDEF('localservice', $t('Yalnız yerel ağlara hizmet ver'), true),
  BOOLDEF('authoritative', $t('Yetkili DHCP sunucusu'), true),
  BOOLDEF('sequential_ip', $t('IP\'leri sırayla dağıt')),
  BOOLDEF('filter_aaaa', $t('IPv6 (AAAA) kayıtlarını süz')),
  BOOLDEF('filter_a', $t('IPv4 (A) kayıtlarını süz')),
  BOOLDEF('logqueries', $t('Sorguları günlüğe yaz')),
  { key: 'cachesize', label: $t('Önbellek boyutu'), type: 'number', min: 0, max: 10000, placeholder: '1000' },
  { key: 'dnsforwardmax', label: $t('Eşzamanlı sorgu sınırı'), type: 'number', min: 1, max: 1000 },
];
const dnsModel = ref(null), dnsSec = ref(''), saving = ref(false);
watch(data, (d) => {
  const s = byType(d?.sections, 'dnsmasq')[0];
  dnsSec.value = s?.['.name'] || '';
  dnsModel.value = toForm(dnsFields, s || {});
});
async function saveDns() {
  saving.value = true;
  try { await saveSection('dhcp', { section: dnsSec.value, type: 'dnsmasq', values: fromForm(dnsFields, dnsModel.value) }); reload(); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}

const poolFields = computed(() => [
  { key: 'interface', label: $t('Arabirim'), type: 'select', options: () => (data.value?.ifs || []).map((x) => [x, x]) },
  BOOLDEF('ignore', $t('Bu arabirimde DHCP kapalı')),
  { key: 'start', label: $t('Başlangıç (son hane)'), type: 'number', min: 1, max: 65000, show: (v) => !v.ignore },
  { key: 'limit', label: $t('Adres sayısı'), type: 'number', min: 1, max: 65000, show: (v) => !v.ignore },
  { key: 'leasetime', label: $t('Kira süresi'), placeholder: '12h, 30m, infinite', show: (v) => !v.ignore },
  BOOLDEF('force', $t('Başka DHCP sunucusu olsa da çalış'), false, { show: (v) => !v.ignore }),
  { key: 'dhcp_option', label: $t('DHCP seçenekleri'), type: 'list', placeholder: '6,192.168.1.2 (DNS)', show: (v) => !v.ignore },
  { key: 'dhcpv4', label: 'DHCPv4', type: 'select', options: o(['', $t('Varsayılan')], ['server', $t('Sunucu')], ['disabled', $t('Kapalı')]) },
  { key: 'dhcpv6', label: 'DHCPv6', type: 'select', options: [['', $t('Varsayılan')], ...RA] },
  { key: 'ra', label: 'Router Advertisement', type: 'select', options: [['', $t('Varsayılan')], ...RA] },
  { key: 'ra_flags', label: $t('RA bayrakları'), type: 'multi', options: o(['managed-config', $t('Yönetilen (M)')], ['other-config', $t('Diğer (O)')], ['home-agent', 'Home agent']), show: (v) => v.ra === 'server' || v.ra === 'hybrid' },
  BOOLDEF('ra_slaac', 'SLAAC', true, { show: (v) => v.ra === 'server' || v.ra === 'hybrid' }),
  { key: 'ndp', label: $t('NDP aktarma'), type: 'select', options: o(['', $t('Varsayılan')], ['disabled', $t('Kapalı')], ['relay', $t('Aktarma')], ['hybrid', $t('Karma')]) },
  BOOLDEF('master', $t('Ana (üst bağlantı) arabirim')),
  { key: 'dns', label: $t('Duyurulan IPv6 DNS'), type: 'list' },
  BOOLDEF('dns_service', $t('Kendi DNS\'ini duyur'), true),
]);
const hostFields = [
  { key: 'name', label: $t('Cihaz adı') },
  { key: 'mac', label: $t('MAC adresleri'), type: 'list', placeholder: 'aa:bb:cc:dd:ee:ff' },
  { key: 'ip', label: $t('IPv4 adresi') },
  { key: 'hostid', label: $t('IPv6 sonek (hex)'), placeholder: '23' },
  { key: 'leasetime', label: $t('Kira süresi'), placeholder: 'infinite' },
  BOOLDEF('dns', $t('Adı DNS\'e ekle'), true),
];
const domFields = [{ key: 'name', label: $t('Alan adı'), placeholder: 'nas.lan' }, { key: 'ip', label: $t('IP adresi') }];
const cnameFields = [{ key: 'cname', label: $t('Takma ad'), placeholder: 'dosya.lan' }, { key: 'target', label: $t('Hedef ad'), placeholder: 'nas.lan' }];
const L = (x) => asList(x).join(' ');
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('DHCP ve DNS') }}</h1><p>{{ $t('dnsmasq / odhcpd: DHCP havuzları, statik kiralar, yerel DNS kayıtları.') }}</p></div></div>
  <Tabs v-model="tab" :tabs="[['general', $t('DNS ayarları')], ['pools', $t('DHCP havuzları')], ['hosts', $t('Statik kiralar')], ['records', $t('DNS kayıtları')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <div v-if="tab === 'general' && dnsModel" class="panel"><div class="panel-h"><h2>{{ $t('DNS ayarları') }}</h2></div>
        <SchemaForm :fields="dnsFields" :model="dnsModel" :uci="['dhcp', 'dnsmasq', dnsSec]" />
        <div class="row" style="margin-top:16px"><button class="btn btn-primary right" :disabled="saving" @click="saveDns"><span v-if="saving" class="spin" />{{ $t('Kaydet') }}</button></div>
      </div>
      <CrudList v-if="tab === 'pools'" config="dhcp" type="dhcp" :noun="$t('DHCP havuzu')" :sections="data.sections" :fields="poolFields" wide
        :defaults="{ start: '100', limit: '150', leasetime: '12h' }"
        :columns="[{ label: $t('Arabirim'), value: (s) => s.interface || s['.name'] }, { label: 'DHCPv4', value: (s) => (s.ignore === '1' ? $t('kapalı') : `${s.start || 100} + ${s.limit || 150}`) },
                   { label: $t('Kira'), value: (s) => s.leasetime }, { label: 'DHCPv6 / RA', value: (s) => `${s.dhcpv6 || '—'} / ${s.ra || '—'}` }]" @changed="reload" />
      <CrudList v-if="tab === 'hosts'" config="dhcp" type="host" :noun="$t('statik kira')" :sections="data.sections" :fields="hostFields"
        :columns="[{ label: $t('Ad'), value: (s) => s.name }, { label: 'MAC', value: (s) => L(s.mac), mono: true, small: true }, { label: 'IP', value: (s) => s.ip, mono: true }, { label: $t('Kira'), value: (s) => s.leasetime }]" @changed="reload" />
      <div v-if="tab === 'records'" class="stack" style="gap:28px">
        <CrudList config="dhcp" type="domain" :noun="$t('A/AAAA kaydı')" :title="$t('Ad → IP kayıtları')" :sections="data.sections" :fields="domFields"
          :columns="[{ label: $t('Ad'), value: (s) => s.name }, { label: 'IP', value: (s) => s.ip, mono: true }]" @changed="reload" />
        <CrudList config="dhcp" type="cname" noun="CNAME" :title="$t('Takma adlar (CNAME)')" :sections="data.sections" :fields="cnameFields"
          :columns="[{ label: $t('Takma ad'), value: (s) => s.cname }, { label: $t('Hedef'), value: (s) => s.target }]" @changed="reload" />
      </div>
    </template>
  </Busy>
</template>
