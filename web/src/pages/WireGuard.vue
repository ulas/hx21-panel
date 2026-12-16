<script setup>
// WireGuard: arayüzler (proto wireguard) ve eşleri (wireguard_<arayüz> bölümleri).
// İstemci için hazır .conf indirilebilir; anahtarlar "Üret" düğmesiyle router'da üretilir ya da elle girilir.
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Plus, Pencil, Trash2, FileDown, Copy } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { getCfg, byType, toForm, fromForm, saveSection, asList } from '../lib/cfg';
import { toast, toastErr, ask, afterApply } from '../lib/store';
import { useLoad, usePoll, bytes, duration } from '../lib/util';
import { BOOLDEF } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import Modal from '../ui/Modal.vue';
import SchemaForm from '../ui/SchemaForm.vue';
import CrudList from '../ui/CrudList.vue';
import Field from '../ui/Field.vue';
import Toggle from '../ui/Toggle.vue';

const { data, loading, error, reload } = useLoad(async () => {
  const [w, n] = await Promise.all([hx('wg_list'), getCfg('network')]);
  return { ...w, sections: n.sections };
});
const live = ref(null);
usePoll(async () => { live.value = await hx('wg_list'); }, 5000);
const ifaces = computed(() => live.value?.ifaces || data.value?.ifaces || []);
const statusOf = (iface, pub) => ifaces.value.find((i) => i.name === iface)?.peers.find((p) => p.public_key === pub)?.status || null;

async function genKeys(m) {
  const k = await hx('wg_keygen');
  m.private_key = k.private_key;
  if ('public_key' in m) m.public_key = k.public_key;
}
async function genPsk(m) { m.preshared_key = (await hx('wg_keygen', { psk: true })).psk; }

// ── arayüz oluştur / düzenle
const ifFields = [
  { key: 'private_key', label: $t('Gizli anahtar'), mono: true, action: { label: $t('Üret'), run: genKeys }, hint: $t('Router\'ın WireGuard anahtarı') },
  { key: 'listen_port', label: $t('Dinleme portu (UDP)'), type: 'number', min: 1, max: 65535 },
  { key: 'addresses', label: $t('Arayüz adresleri'), type: 'list', placeholder: '10.9.0.1/24', hint: $t('VPN ağında router\'ın adresi') },
  { key: 'mtu', label: 'MTU', type: 'number', min: 576, max: 9200, placeholder: '1420' },
];
const create = ref(null), creating = ref(false);
function openCreate() {
  const used = new Set(ifaces.value.map((i) => i.name));
  let n = 0; while (used.has('wg' + n)) n++;
  create.value = { name: 'wg' + n, private_key: '', listen_port: String(51820 + n), addresses: [], zone: (data.value?.zones || []).includes('lan') ? 'lan' : '', inZone: true, open_port: true };
}
async function doCreate() {
  const c = create.value;
  creating.value = true;
  try {
    const r = await hx('wg_create', { name: c.name, private_key: c.private_key, listen_port: Number(c.listen_port), addresses: c.addresses, zone: c.inZone ? c.zone : '', open_port: c.open_port });
    afterApply(r, $t('WireGuard arayüzü oluşturuldu'));
    create.value = null; reload();
  } catch (e) { toastErr(e); } finally { creating.value = false; }
}
const edit = ref(null), saving = ref(false);
function openEdit(i) {
  const s = (data.value.sections || []).find((x) => x['.name'] === i.name) || {};
  edit.value = { name: i.name, model: toForm(ifFields, s) };
}
async function saveEdit() {
  saving.value = true;
  try { await saveSection('network', { section: edit.value.name, values: fromForm(ifFields, edit.value.model) }); edit.value = null; reload(); }
  catch (e) { toastErr(e); } finally { saving.value = false; }
}
async function delIface(i) {
  if (!(await ask({ title: $t('WireGuard arayüzünü sil'), text: $t('"{0}" arayüzü, tüm eşleri ve güvenlik duvarı kuralı silinecek.', i.name), okText: $t('Sil'), danger: true }))) return;
  try { afterApply(await hx('wg_delete', { name: i.name }), $t('Silindi')); reload(); } catch (e) { toastErr(e); }
}

// ── eşler
const peerFields = [
  { key: 'description', label: $t('Ad'), placeholder: $t('ör. Telefon') },
  { key: 'private_key', label: $t('İstemcinin gizli anahtarı'), mono: true, action: { label: $t('Anahtar üret'), run: genKeys },
    hint: $t('İsteğe bağlı: girilirse .conf dosyası hazır gelir. Boş bırakılırsa istemci kendi anahtarını üretir.') },
  { key: 'public_key', label: $t('İstemcinin açık anahtarı'), mono: true, hint: $t('Gizli anahtar girildiyse boş bırakılabilir, hesaplanır') },
  { key: 'preshared_key', label: $t('Ön paylaşımlı anahtar'), mono: true, action: { label: $t('Üret'), run: genPsk }, hint: $t('İsteğe bağlı ek güvenlik') },
  { key: 'allowed_ips', label: $t('İzinli IP\'ler'), type: 'list', placeholder: '10.9.0.2/32', hint: $t('İstemcinin VPN adresi (/32)') },
  BOOLDEF('route_allowed_ips', $t('İzinli IP\'lere rota ekle')),
  { key: 'endpoint_host', label: $t('Uç nokta adresi'), placeholder: $t('İstemci için boş bırakın') },
  { key: 'endpoint_port', label: $t('Uç nokta portu'), type: 'number', min: 1, max: 65535 },
  { key: 'persistent_keepalive', label: $t('Bağlantıyı canlı tut (sn)'), type: 'number', min: 0, max: 65535, placeholder: '25' },
];
async function peerValues(v) {
  if (v.private_key && !v.public_key) v.public_key = (await hx('wg_pubkey', { key: v.private_key })).public_key;
  if (!v.public_key) throw new Error($t('Açık anahtar ya da gizli anahtar gerekli'));
}
function nextIp(i) {
  const a = (i.addresses || [])[0];
  const m = a && a.match(/^(\d+\.\d+\.\d+)\.(\d+)\//);
  if (!m) return [];
  const used = new Set([+m[2]]);
  for (const p of byType(data.value?.sections, 'wireguard_' + i.name)) for (const x of asList(p.allowed_ips)) { const q = x.match(/^(\d+\.\d+\.\d+)\.(\d+)\/32$/); if (q && q[1] === m[1]) used.add(+q[2]); }
  let h = 2; while (used.has(h) && h < 254) h++;
  return [`${m[1]}.${h}/32`];
}
const ago = (t) => (t ? $t('{0} önce', duration(Math.max(0, Math.floor(Date.now() / 1000) - t))) : $t('hiç'));

// ── .conf indirme
const conf = ref(null), confBusy = ref(false);
async function openConf(i, p) {
  conf.value = { iface: i.name, peer: p['.name'], endpoint: '', allowed: '0.0.0.0/0, ::/0', text: '', name: '', has_private_key: true };
  await buildConf(true);
}
async function buildConf(first) {
  const c = conf.value;
  confBusy.value = true;
  try {
    const r = await hx('wg_conf', { iface: c.iface, peer: c.peer, ...(first ? {} : { endpoint: c.endpoint }), allowed: c.allowed });
    Object.assign(c, { text: r.text, name: r.name, has_private_key: r.has_private_key });
    if (first) c.endpoint = r.endpoint || '';
  } catch (e) { toastErr(e); } finally { confBusy.value = false; }
}
function download() {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([conf.value.text], { type: 'text/plain' }));
  a.download = conf.value.name; a.click(); URL.revokeObjectURL(a.href);
}
async function copyKey(k) {
  try { await navigator.clipboard.writeText(k); toast($t('Kopyalandı')); } catch { toast(k); }
}
</script>

<template>
  <div class="page-head"><div><h1>WireGuard</h1><p>{{ $t('Telefon ve bilgisayarlardan eve güvenli bağlantı (VPN).') }}</p></div>
    <button class="btn btn-primary right" @click="openCreate"><Plus />{{ $t('Arayüz ekle') }}</button></div>
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <div v-if="!ifaces.length" class="card"><div class="card-b empty">{{ $t('Henüz WireGuard arayüzü yok. "Arayüz ekle" ile başlayın.') }}</div></div>
      <div v-for="i in ifaces" :key="i.name" class="wg-block">
        <div class="card">
          <div class="card-h"><h2>{{ i.name }}</h2>
            <span class="badge" :class="i.up ? 'ok' : ''">{{ i.up ? $t('Çalışıyor') : $t('Kapalı') }}</span>
            <span class="right row" style="gap:4px">
              <button class="ibtn" :aria-label="$t('Arayüzü düzenle') + ' ' + i.name" :title="$t('Düzenle')" @click="openEdit(i)"><Pencil /></button>
              <button class="ibtn danger" :aria-label="$t('Arayüzü sil') + ' ' + i.name" :title="$t('Sil')" @click="delIface(i)"><Trash2 /></button>
            </span>
          </div>
          <div class="card-b kv wg-kv">
            <span>{{ $t('Açık anahtar') }}</span><b class="mono small">{{ i.public_key || '—' }}
              <button v-if="i.public_key" class="ibtn ghost-ico" :aria-label="$t('Kopyala')" :title="$t('Kopyala')" @click="copyKey(i.public_key)"><Copy /></button></b>
            <span>{{ $t('Port') }}</span><b>{{ i.listen_port || '—' }} / UDP</b>
            <span>{{ $t('Adresler') }}</span><b class="mono">{{ i.addresses.join(', ') || '—' }}</b>
            <span>{{ $t('Güvenlik duvarı bölgesi') }}</span><b>{{ i.zone || $t('yok') }}</b>
          </div>
        </div>
        <CrudList config="network" :type="'wireguard_' + i.name" :noun="$t('eş')" :title="$t('Eşler (istemciler)')" :sections="data.sections" :fields="peerFields"
          wide toggle="disabled" toggle-invert :save-values="peerValues" :defaults="{ allowed_ips: nextIp(i), persistent_keepalive: '25' }"
          :columns="[{ label: $t('Ad'), value: (s) => s.description || s['.name'] }, { label: $t('İzinli IP\'ler'), value: (s) => asList(s.allowed_ips).join(', '), mono: true },
                     { label: $t('Son el sıkışma'), value: (s) => ago(statusOf(i.name, s.public_key)?.handshake) },
                     { label: $t('Gelen / giden'), value: (s) => { const t = statusOf(i.name, s.public_key); return t ? `${bytes(t.rx)} / ${bytes(t.tx)}` : '—'; } }]"
          @changed="reload">
          <template #actions="{ s }">
            <button class="ibtn" :aria-label="$t('.conf indir') + ' ' + (s.description || s['.name'])" :title="$t('İstemci yapılandırması (.conf)')" @click="openConf(i, s)"><FileDown /></button>
          </template>
        </CrudList>
      </div>
    </template>
  </Busy>

  <Modal v-if="create" :title="$t('Yeni WireGuard arayüzü')" wide @close="create = null">
    <form class="form" @submit.prevent="doCreate">
      <Field :label="$t('Arayüz adı')" :hint="$t('Harf, rakam ve _ (en fazla 12)')"><input class="inp" v-model="create.name" :aria-label="$t('Arayüz adı')" /></Field>
      <Field :label="$t('Gizli anahtar')"><div class="inp-group"><input class="inp mono" v-model="create.private_key" :aria-label="$t('Gizli anahtar')" spellcheck="false" />
        <button type="button" class="btn btn-soft btn-sm" @click="genKeys(create)">{{ $t('Üret') }}</button></div></Field>
      <Field :label="$t('Dinleme portu (UDP)')"><input class="inp" type="number" min="1" max="65535" style="max-width:180px" v-model="create.listen_port" :aria-label="$t('Dinleme portu (UDP)')" /></Field>
      <Field :label="$t('Arayüz adresi')" :hint="$t('VPN ağında router\'ın adresi; istemciler aynı ağdan adres alır')">
        <input class="inp" :value="create.addresses.join(', ')" @input="create.addresses = $event.target.value.split(/[\s,]+/).filter(Boolean)" placeholder="10.9.0.1/24" :aria-label="$t('Arayüz adresi')" /></Field>
      <Field :label="$t('Güvenlik duvarı bölgesine ekle')" :hint="$t('VPN istemcileri bu bölgedeki cihazlara erişir')">
        <div class="row" style="gap:10px"><Toggle v-model="create.inZone" :label="$t('Güvenlik duvarı bölgesine ekle')" />
          <select v-if="create.inZone" class="inp" style="max-width:160px" v-model="create.zone" :aria-label="$t('Bölge')"><option v-for="z in data?.zones || []" :key="z" :value="z">{{ z }}</option></select></div></Field>
      <Field :label="$t('WAN\'da UDP portunu aç')" :hint="$t('İnternetten bağlanabilmek için gerekli')"><Toggle v-model="create.open_port" :label="$t('WAN\'da UDP portunu aç')" /></Field>
    </form>
    <template #footer>
      <button class="btn btn-ghost" @click="create = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="creating" @click="doCreate"><span v-if="creating" class="spin" />{{ $t('Oluştur') }}</button>
    </template>
  </Modal>

  <Modal v-if="edit" :title="$t('{0} düzenle', edit.name)" wide @close="edit = null">
    <SchemaForm :fields="ifFields" :model="edit.model" :uci="['network', 'interface', edit.name]" />
    <template #footer>
      <button class="btn btn-ghost" @click="edit = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="saving" @click="saveEdit"><span v-if="saving" class="spin" />{{ $t('Kaydet') }}</button>
    </template>
  </Modal>

  <Modal v-if="conf" :title="$t('İstemci yapılandırması (.conf)')" wide @close="conf = null">
    <div class="form">
      <Field :label="$t('Sunucu adresi')" :hint="$t('İstemcinin bağlanacağı adres: DDNS alan adı ya da WAN IP\'si')">
        <input class="inp" v-model="conf.endpoint" @change="buildConf(false)" :aria-label="$t('Sunucu adresi')" /></Field>
      <Field :label="$t('Tünelden geçecek ağlar')" :hint="$t('0.0.0.0/0, ::/0 = tüm trafik; yalnız ev ağı için ör. 192.168.1.0/24, 10.9.0.0/24')">
        <input class="inp mono" v-model="conf.allowed" @change="buildConf(false)" :aria-label="$t('Tünelden geçecek ağlar')" /></Field>
    </div>
    <div v-if="!conf.has_private_key" class="note" style="margin:12px 0">{{ $t('Bu eşin gizli anahtarı router\'da yok: dosyadaki PrivateKey satırını istemcide doldurun.') }}</div>
    <textarea class="inp mono" rows="12" readonly :value="conf.text" :aria-label="$t('Yapılandırma')" style="width:100%;margin-top:12px" />
    <template #footer>
      <button class="btn btn-ghost" @click="conf = null">{{ $t('Kapat') }}</button>
      <button class="btn btn-primary" :disabled="confBusy || !conf.text" @click="download"><FileDown />{{ $t('İndir') }}</button>
    </template>
  </Modal>
</template>

<style scoped>
.wg-block { display: grid; gap: 12px; margin-bottom: 20px; }
.wg-kv b { word-break: break-all; }
</style>
