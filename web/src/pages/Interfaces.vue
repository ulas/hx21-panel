<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { useRouter } from 'vue-router';
import { Plus, Pencil, Trash2, RefreshCw, Power } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import { useLoad, bytes, duration } from '../lib/util';
import { getCfg, toForm, fromForm, saveSection, deleteSection, byType } from '../lib/cfg';
import { PROTO, BOOLDEF, o } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';
import Modal from '../ui/Modal.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';

const tab = ref('ifaces');
const { data, loading, error, reload } = useLoad(async () => {
  const [l, n] = await Promise.all([hx('iface_list'), getCfg('network')]);
  return { ...l, sections: n.sections };
});
const devNames = computed(() => {
  const d = data.value;
  if (!d) return [];
  return [...new Set([...d.devices.map((x) => x.name), ...byType(d.sections, 'device').map((s) => s.name).filter(Boolean)])].sort();
});
const ifNames = computed(() => (data.value?.interfaces || []).map((i) => i.name));

const P = (...p) => (v) => p.includes(v.proto);
const ifFields = computed(() => [
  { key: 'proto', label: $t('Protokol'), type: 'select', options: PROTO },
  { key: 'device', label: $t('Cihaz'), datalist: () => devNames.value, placeholder: $t('ör. br-lan, eth1, wan') },
  BOOLDEF('auto', $t('Açılışta başlat'), true),
  { key: 'ipaddr', label: $t('IPv4 adresi'), placeholder: $t('192.168.1.1 ya da 192.168.1.1/24'), show: P('static') },
  { key: 'netmask', label: $t('Ağ maskesi'), placeholder: '255.255.255.0', show: P('static') },
  { key: 'gateway', label: $t('Ağ geçidi'), show: P('static') },
  { key: 'broadcast', label: $t('Yayın adresi'), show: P('static') },
  { key: 'hostname', label: $t('DHCP\'ye gönderilen ad'), show: P('dhcp') },
  { key: 'clientid', label: $t('İstemci kimliği'), show: P('dhcp') },
  { key: 'username', label: $t('PPPoE kullanıcı adı'), show: P('pppoe') },
  { key: 'password', label: $t('PPPoE parolası'), type: 'password', show: P('pppoe') },
  { key: 'service', label: $t('Hizmet adı'), show: P('pppoe') },
  { key: 'ac', label: $t('Erişim yoğunlaştırıcı'), show: P('pppoe') },
  { key: 'keepalive', label: $t('LCP yaşam sinyali'), placeholder: '5 1', show: P('pppoe') },
  BOOLDEF('defaultroute', $t('Varsayılan rota'), true, { show: P('dhcp', 'pppoe', 'dhcpv6') }),
  BOOLDEF('peerdns', $t('Sağlayıcının DNS\'ini kullan'), true, { show: P('dhcp', 'pppoe', 'dhcpv6') }),
  { key: 'dns', label: $t('Özel DNS sunucuları'), type: 'list', placeholder: '1.1.1.1' },
  { key: 'metric', label: $t('Rota metriği'), type: 'number', min: 0, max: 9999 },
  { key: 'mtu', label: 'MTU', type: 'number', min: 576, max: 9200 },
  BOOLDEF('force_link', $t('Taşıyıcı yokken de çalış')),
  { key: 'ipv6', label: 'IPv6 (PPP)', type: 'select', options: o(['', $t('Varsayılan')], ['auto', $t('Otomatik')], ['1', $t('Açık')], ['0', $t('Kapalı')]), show: P('pppoe') },
  { key: 'reqaddress', label: $t('IPv6 adres isteği'), type: 'select', options: o(['', $t('Varsayılan')], 'try', 'force', 'none'), show: P('dhcpv6') },
  { key: 'reqprefix', label: $t('İstenen önek'), placeholder: $t('auto ya da 56'), show: P('dhcpv6') },
  { key: 'ip6assign', label: $t('IPv6 önek ataması (uzunluk)'), type: 'number', min: 0, max: 64, show: P('static') },
  { key: 'ip6hint', label: $t('IPv6 alt önek ipucu'), show: P('static') },
  { key: 'ip6addr', label: $t('IPv6 adresleri'), type: 'list', placeholder: 'fd00::1/64', show: P('static') },
  { key: 'ip6gw', label: $t('IPv6 ağ geçidi'), show: P('static') },
  { key: 'ip6prefix', label: $t('Yönlendirilen IPv6 önekleri'), type: 'list', show: P('static') },
  BOOLDEF('delegate', $t('IPv6 önek devri'), true),
]);

const edit = ref(null), busy = ref('');
const router = useRouter();
function open(i) {
  if (i?.config?.proto === 'wireguard') { router.push('/vpn/wireguard'); return; }
  edit.value = { name: i?.name || '', isNew: !i, model: toForm(ifFields.value, i?.config || { proto: 'static' }) };
}
async function save() {
  busy.value = 'save';
  try {
    await saveSection('network', { section: edit.value.isNew ? '' : edit.value.name, type: 'interface', name: edit.value.isNew ? edit.value.name : '', values: fromForm(ifFields.value, edit.value.model) });
    edit.value = null; reload();
  } catch (e) { toastErr(e); } finally { busy.value = ''; }
}
async function del(i) {
  if (!(await ask({ title: $t('Arabirimi sil'), text: $t('"{0}" arabirimi silinecek. Bu ağa bağlı cihazlar bağlantıyı kaybedebilir.', i.name), okText: $t('Sil'), danger: true }))) return;
  try { await deleteSection('network', i.name); reload(); } catch (e) { toastErr(e); }
}
async function action(i, a) {
  if (a === 'down' && !(await ask({ title: $t('Arabirimi durdur'), text: $t('"{0}" durdurulacak. Panele bu arabirim üzerinden bağlıysanız erişim kesilir.', i.name), okText: $t('Durdur'), danger: true }))) return;
  busy.value = i.name + a;
  try { await hx('iface_action', { name: i.name, action: a }); toast(a === 'down' ? `${i.name} durduruldu` : $t('{0} yeniden bağlanıyor', i.name)); setTimeout(reload, 1500); }
  catch (e) { toastErr(e); } finally { busy.value = ''; }
}

const devFields = computed(() => [
  { key: 'name', label: $t('Ad'), placeholder: $t('br-iot ya da eth0.10') },
  { key: 'type', label: $t('Tür'), type: 'select', options: o(['', $t('Ethernet ayarı')], ['bridge', $t('Köprü (bridge)')], ['8021q', 'VLAN (802.1q)'], ['8021ad', 'VLAN (802.1ad)']) },
  { key: 'ports', label: $t('Köprü portları'), type: 'list', datalist: () => devNames.value, show: (v) => v.type === 'bridge' },
  { key: 'ifname', label: $t('Ana cihaz'), datalist: () => devNames.value, show: (v) => v.type === '8021q' || v.type === '8021ad' },
  { key: 'vid', label: $t('VLAN kimliği'), type: 'number', min: 1, max: 4094, show: (v) => v.type === '8021q' || v.type === '8021ad' },
  { key: 'macaddr', label: $t('MAC adresi'), placeholder: $t('boş = varsayılan') },
  { key: 'mtu', label: 'MTU', type: 'number', min: 576, max: 9200 },
  BOOLDEF('bridge_empty', $t('Portsuz da köprüyü kur'), false, { show: (v) => v.type === 'bridge' }),
  BOOLDEF('stp', 'STP', false, { show: (v) => v.type === 'bridge' }),
  BOOLDEF('igmp_snooping', $t('IGMP gözetleme'), false, { show: (v) => v.type === 'bridge' }),
  BOOLDEF('ipv6', 'IPv6', true),
]);
const vlanFields = computed(() => [
  { key: 'device', label: $t('Köprü'), datalist: () => byType(data.value?.sections, 'device').filter((s) => s.type === 'bridge').map((s) => s.name) },
  { key: 'vlan', label: $t('VLAN kimliği'), type: 'number', min: 1, max: 4094 },
  { key: 'ports', label: $t('Portlar'), type: 'list', placeholder: 'lan1:u* lan2:t', hint: $t(':u etiketsiz, :t etiketli, * birincil VLAN') },
]);
const zoneClass = (z) => (z === 'wan' ? 'badge' : 'badge ok');
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Arabirimler') }}</h1><p>{{ $t('Mantıksal ağlar, cihazlar, köprüler ve VLAN\'lar.') }}</p></div></div>
  <Tabs v-model="tab" :tabs="[['ifaces', $t('Arabirimler')], ['devices', $t('Cihazlar')], ['vlan', $t('Köprü VLAN')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data && tab === 'ifaces'">
      <div class="row" style="margin-bottom:12px"><button class="btn btn-soft btn-sm right" @click="open(null)"><Plus />{{ $t('Arabirim ekle') }}</button></div>
      <div class="tbl-wrap">
        <table class="tbl">
          <thead><tr><th>{{ $t('Ad') }}</th><th>{{ $t('Durum') }}</th><th>{{ $t('Protokol / cihaz') }}</th><th>{{ $t('Adresler') }}</th><th>{{ $t('Trafik') }}</th><th></th></tr></thead>
          <tbody>
            <tr v-for="i in data.interfaces" :key="i.name">
              <td><b>{{ i.name }}</b><div v-if="i.zone"><span :class="zoneClass(i.zone)">{{ i.zone }}</span></div></td>
              <td><span v-if="i.up" class="badge ok">{{ $t('açık') }}</span><span v-else class="badge">{{ $t('kapalı') }}</span>
                <div class="small muted" v-if="i.up">{{ duration(i.uptime) }}</div>
                <div class="small" v-if="i.error" style="color:var(--err-fg)">{{ i.error }}</div></td>
              <td>{{ i.config.proto || '—' }}<div class="small muted mono">{{ i.device || i.config.device || '—' }}</div></td>
              <td class="small mono"><div v-for="a in [...i.ipv4, ...i.ipv6, ...i.ipv6prefix]" :key="a">{{ a }}</div><span v-if="!i.ipv4.length && !i.ipv6.length" class="muted">—</span></td>
              <td class="small nowrap"><template v-if="i.stats">↓ {{ bytes(i.stats.rx) }}<br />↑ {{ bytes(i.stats.tx) }}</template><span v-else class="muted">—</span></td>
              <td class="act">
                <template v-if="i.name !== 'loopback'">
                  <button class="ibtn" :disabled="!!busy" @click="action(i, 'reconnect')" :title="$t('Yeniden bağlan')" :aria-label="$t('Yeniden bağlan')"><span v-if="busy === i.name + 'reconnect'" class="spin" /><RefreshCw v-else /></button>
                  <button class="ibtn" :disabled="!!busy || !i.up" @click="action(i, 'down')" :title="$t('Durdur')" :aria-label="$t('Durdur')"><Power /></button>
                  <button class="ibtn" :aria-label="$t('Düzenle')" :title="$t('Düzenle')" @click="open(i)"><Pencil /></button>
                  <button class="ibtn danger" @click="del(i)" :title="$t('Sil')" :aria-label="$t('Sil')"><Trash2 /></button>
                </template>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="note" style="margin-top:12px">Ağ ayarı değişikliklerinden sonra panel 90 sn içinde onay ister; onaylanmazsa ayarlar otomatik geri alınır.</p>
    </template>
    <CrudList v-if="data && tab === 'devices'" config="network" type="device" noun="cihaz" :sections="data.sections" :fields="devFields" wide
      :columns="[{ label: $t('Ad'), value: (s) => s.name }, { label: $t('Tür'), value: (s) => ({ bridge: $t('Köprü'), '8021q': 'VLAN', '8021ad': 'VLAN (QinQ)' }[s.type] || 'Ethernet') },
                 { label: $t('Portlar / ana cihaz'), value: (s) => (Array.isArray(s.ports) ? s.ports.join(' ') : s.ports) || s.ifname, mono: true, small: true },
                 { label: 'VLAN', value: (s) => s.vid }]" @changed="reload" />
    <CrudList v-if="data && tab === 'vlan'" config="network" type="bridge-vlan" noun="VLAN" :sections="data.sections" :fields="vlanFields"
      :columns="[{ label: $t('Köprü'), value: (s) => s.device }, { label: 'VLAN', value: (s) => s.vlan }, { label: $t('Portlar'), value: (s) => [].concat(s.ports || []).join(' '), mono: true, small: true }]" @changed="reload" />

    <Modal v-if="edit" :title="edit.isNew ? $t('Yeni arabirim') : `${edit.name} arabirimi`" wide @close="edit = null">
      <form @submit.prevent="save">
        <div class="form" v-if="edit.isNew" style="margin-bottom:14px">
          <div class="field"><label>{{ $t('Ad') }}</label><div><input class="inp" v-model="edit.name" :aria-label="$t('Ad')" :placeholder="$t('ör. iot')" /><div class="hint">{{ $t('Harf, rakam ve _ (sonradan değiştirilemez)') }}</div></div></div>
        </div>
        <SchemaForm :fields="ifFields" :model="edit.model" :uci="['network', 'interface', edit.name]" />
      </form>
      <template #footer>
        <button class="btn btn-ghost" @click="edit = null">{{ $t('Vazgeç') }}</button>
        <button class="btn btn-primary" :disabled="!!busy" @click="save"><span v-if="busy === 'save'" class="spin" />{{ $t('Kaydet') }}</button>
      </template>
    </Modal>
  </Busy>
</template>
