<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Search, Pin, Ban, Undo2, Cable, Wifi, Pencil, Building2 } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import { usePoll, bytes, duration, bandLabel } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Signal from '../ui/Signal.vue';
import Modal from '../ui/Modal.vue';
import Field from '../ui/Field.vue';

const list = ref(null), err = ref(''), q = ref(''), only = ref('online');
const { refresh } = usePoll(async () => {
  try { list.value = (await hx('clients')).clients; err.value = ''; } catch (e) { err.value = e.message; throw e; }
}, 5000);

const rows = computed(() => (list.value || [])
  .filter((c) => only.value === 'all' || (only.value === 'online' ? c.online : c.blocked))
  .filter((c) => !q.value || [c.name, c.ip, c.mac].some((x) => x && x.toLowerCase().includes(q.value.toLowerCase())))
  .sort((a, b) => (b.online ? 1 : 0) - (a.online ? 1 : 0) || (a.name || '\uffff').localeCompare(b.name || '\uffff', 'tr')));
function ctip(c) {
  const w = c.wifi;
  const random = /^.[26ae]/i.test(c.mac);
  return [
    c.name || $t('Adsız cihaz'),
    $t('Durum: {0}{1}', c.online ? $t('Çevrimiçi') : $t('Çevrimdışı'), c.blocked ? ' ' + $t('· interneti engelli') + '' : ''),
    `IPv4: ${c.ip || '—'}${c.static ? ' ' + $t('(sabit)') + '' : ''}`,
    ...(c.ipv6 || []).map((a, i) => `IPv6${c.ipv6.length > 1 ? ' ' + (i + 1) : ''}: ${a}`),
    `MAC: ${c.mac}${random ? ' ' + $t('(rastgele/gizli adres)') + '' : ''}`,
    w ? $t('Bağlantı: Wi-Fi {0}{1}', bandLabel(w.band), w.guest ? ' ' + $t('· misafir') + '' : '') : (c.online ? $t('Bağlantı: Kablolu') : ''),
    w ? $t('Sinyal: {0} dBm', w.signal) : '',
    w?.rate ? $t('Bağlantı hızı: {0} Mbit/s', w.rate) : '',
    w?.connected ? $t('Bağlı kalma: {0}', duration(w.connected)) : '',
    w ? $t('İndirilen: {0}', bytes(w.tx)) : '', w ? $t('Yüklenen: {0}', bytes(w.rx)) : '',
    c.lease ? $t('Kira bitişi: {0}', new Date(c.lease * 1000).toLocaleString('tr-TR', { dateStyle: 'short', timeStyle: 'short' })) : '',
  ].filter(Boolean).join('\n');
}
const counts = computed(() => ({ all: list.value?.length || 0, online: list.value?.filter((c) => c.online).length || 0, blocked: list.value?.filter((c) => c.blocked).length || 0 }));

async function block(c) {
  const on = !c.blocked;
  if (on && !(await ask({ title: $t('İnternet erişimini engelle'), text: $t('{0} cihazının internete çıkışı engellenecek. Yerel ağa erişimi devam eder.', c.name || c.mac), okText: $t('Engelle'), danger: true }))) return;
  try { await hx('client_block', { mac: c.mac, block: on }); toast(on ? $t('Cihaz engellendi') : $t('Engel kaldırıldı')); refresh(); } catch (e) { toastErr(e); }
}

const edit = ref(null);
// ── cihaz ayrıntısı: yeniden adlandır + MAC üretici sorgusu ──
const dev = ref(null);
function openDev(c, ask = false) { dev.value = { c, name: c.name || '', saving: false, look: null, looking: false }; if (ask && !isRandom(c.mac)) lookup(); }
const isRandom = (mac) => /^.[26ae]/i.test(mac || '');
async function saveName() {
  const d = dev.value;
  d.saving = true;
  try { await hx('client_name', { mac: d.c.mac, name: d.name.trim() }); toast(d.name.trim() ? $t('Ad kaydedildi') : $t('Ad kaldırıldı')); dev.value = null; refresh(); }
  catch (e) { toastErr(e); } finally { if (dev.value) dev.value.saving = false; }
}
const LK = { 'MAC Address': $t('MAC adresi'), Vendor: $t('Üretici'), Address: $t('Adres'), 'Block Size': $t('Blok türü'), 'Block Range': $t('Blok aralığı') };
async function lookup() {
  const d = dev.value;
  d.looking = true;
  try { d.look = await hx('mac_lookup', { mac: d.c.mac }, { timeout: 30000 }); }
  catch (e) { toastErr(e); } finally { d.looking = false; }
}
function pin(c) { edit.value = { mac: c.mac, ip: c.ip || '', name: (c.name || '').replace(/[^A-Za-z0-9-]/g, '-').slice(0, 63) }; }
async function savePin() {
  try { await hx('static_set', edit.value); toast($t('Sabit IP atandı (cihaz bir sonraki bağlanışta alır)')); edit.value = null; refresh(); } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head">
    <div><h1>{{ $t('Cihazlar') }}</h1><p>{{ $t('DHCP kiraları, ARP tablosu ve kablosuz istemciler birleştirilir.') }}</p></div>
  </div>
  <div class="row wrap" style="margin-bottom:14px">
    <div class="seg">
      <button :class="{ on: only === 'online' }" @click="only = 'online'">{{ $t('Bağlı (') }}{{ counts.online }})</button>
      <button :class="{ on: only === 'all' }" @click="only = 'all'">{{ $t('Tümü (') }}{{ counts.all }})</button>
      <button :class="{ on: only === 'blocked' }" @click="only = 'blocked'">{{ $t('Engelli (') }}{{ counts.blocked }})</button>
    </div>
    <div class="inp-group right" style="max-width:280px">
      <input class="inp" v-model="q" :placeholder="$t('Ad, IP ya da MAC')" :aria-label="$t('Cihaz ara')" /><span class="icon-btn" style="border:1px solid var(--border);border-left:0;border-radius:0 8px 8px 0;height:38px"><Search /></span>
    </div>
  </div>
  <Busy :loading="!list" :error="!list ? err : ''">
    <div class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th>{{ $t('Cihaz') }}</th><th>{{ $t('Bağlantı') }}</th><th>{{ $t('IP / MAC') }}</th><th>{{ $t('Trafik') }}</th><th></th></tr></thead>
        <tbody>
          <tr v-for="c in rows" :key="c.mac">
            <td>
              <div class="row" tabindex="0" :data-tip="ctip(c)" data-tip-rich style="cursor:help;width:fit-content"><span class="dot" :class="c.online ? 'ok' : ''" /><b>{{ c.name || $t('Adsız cihaz') }}</b><button class="ibtn ghost-ico" @click="openDev(c)" :aria-label="$t('Cihazı düzenle') + ': ' + (c.name || c.mac)" :title="$t('Adını değiştir / üreticiyi sorgula')"><Pencil /></button>
                <span v-if="c.static" class="badge" :title="$t('Bu cihaza DHCP her zaman aynı IP adresini verir')"><Pin style="width:11px;height:11px" />sabit</span>
                <span v-if="c.blocked" class="badge off" title="Bu cihazın internete çıkışı güvenlik duvarıyla engellendi; yerel ağa erişimi sürer">engelli</span>
              </div>
            </td>
            <td class="nowrap">
              <template v-if="c.wifi"><Wifi style="width:14px;height:14px;vertical-align:-2px" /> {{ bandLabel(c.wifi.band) }}<span v-if="c.wifi.guest" class="badge warn" style="margin-left:4px">misafir</span>
                <div class="small muted"><Signal :dbm="c.wifi.signal" /> {{ c.wifi.signal }} dBm<template v-if="c.wifi.rate"> · {{ c.wifi.rate }} Mbit/s</template><template v-if="c.wifi.connected"> · {{ duration(c.wifi.connected) }}</template></div></template>
              <template v-else-if="c.online"><Cable style="width:14px;height:14px;vertical-align:-2px" /> {{ $t('Kablolu') }}</template>
              <span v-else class="muted">{{ $t('çevrimdışı') }}</span>
            </td>
            <td><div>{{ c.ip || '—' }}</div><div class="small muted mono">{{ c.mac }}</div></td>
            <td class="small nowrap"><template v-if="c.wifi">↓ {{ bytes(c.wifi.tx) }}<br />↑ {{ bytes(c.wifi.rx) }}</template><span v-else class="muted">—</span></td>
            <td class="act">
              <button class="ibtn" @click="openDev(c, true)" :title="$t('MAC adresi bilgisi (üretici sorgula)')" :aria-label="$t('MAC adresi bilgisi') + ': ' + c.mac"><Building2 /></button>
              <button class="ibtn" v-if="!c.static" @click="pin(c)" :title="$t('Bu cihaza hep aynı IP’yi ver')" :aria-label="$t('Sabit IP')"><Pin /></button>
              <button class="ibtn" :class="{ danger: !c.blocked }" @click="block(c)" :title="c.blocked ? $t('Engeli kaldır') : $t('Engelle')" :aria-label="c.blocked ? $t('Engeli kaldır') : $t('Engelle')"><Undo2 v-if="c.blocked" /><Ban v-else /></button>
            </td>
          </tr>
          <tr v-if="!rows.length"><td colspan="5" class="empty">{{ $t('Cihaz yok') }}</td></tr>
        </tbody>
      </table>
    </div>
  </Busy>
  <Modal v-if="edit" :title="$t('Sabit IP ata')" @close="edit = null">
    <div class="form">
      <Field :label="$t('Ad')" :hint="$t('Harf, rakam ve - (DNS adı olur)')"><input class="inp" v-model="edit.name" /></Field>
      <Field label="MAC"><input class="inp mono" v-model="edit.mac" disabled /></Field>
      <Field :label="$t('IP adresi')"><input class="inp" v-model="edit.ip" /></Field>
    </div>
    <template #footer><button class="btn btn-ghost" @click="edit = null">{{ $t('Vazgeç') }}</button><button class="btn btn-primary" @click="savePin">{{ $t('Kaydet') }}</button></template>
  </Modal>
  <Modal v-if="dev" :title="dev.c.name || $t('Adsız cihaz')" @close="dev = null">
    <form class="form" @submit.prevent="saveName">
      <Field :label="$t('Cihaz adı')" :hint="$t('Ad DHCP kaydına yazılır; ağda da bu adla bulunur (ör. ad.lan). Boş bırakılırsa kaldırılır.')">
        <input class="inp" v-model="dev.name" maxlength="63" :placeholder="$t('ör. salon-tv')" />
      </Field>
      <Field label="MAC"><span class="mono">{{ dev.c.mac }}</span></Field>
      <Field v-if="dev.c.ip" label="IPv4"><span class="mono">{{ dev.c.ip }}</span></Field>
    </form>
    <div class="card" style="margin-top:16px">
      <div class="card-h"><Building2 style="width:17px;height:17px" /><h2>{{ $t('MAC adresi bilgisi') }}</h2>
        <button class="btn btn-soft btn-sm right" :disabled="dev.looking || isRandom(dev.c.mac)" @click="lookup"><span v-if="dev.looking" class="spin" /><Search v-else />{{ $t('Sorgula') }}</button></div>
      <div class="card-b">
        <p v-if="isRandom(dev.c.mac)" class="small muted" style="margin:0">{{ $t('Bu cihaz rastgele (gizli) MAC adresi kullanıyor; üretici bilgisi yoktur.') }}</p>
        <p v-else-if="!dev.look" class="small muted" style="margin:0">{{ $t('Üretici bilgisi aruljohn.com MAC veritabanından router üzerinden sorgulanır.') }}</p>
        <div v-else-if="dev.look.rows.length" class="kv">
          <template v-for="r in dev.look.rows" :key="r.k"><span>{{ $t(LK[r.k] || r.k) }}</span><b>{{ r.v }}</b></template>
        </div>
        <p v-else class="small muted" style="margin:0">{{ $t('Bu MAC adresi için kayıt bulunamadı.') }}</p>
      </div>
    </div>
    <template #footer>
      <button class="btn btn-ghost" @click="dev = null">{{ $t('Vazgeç') }}</button>
      <button class="btn btn-primary" :disabled="dev.saving" @click="saveName"><span v-if="dev.saving" class="spin" />{{ $t('Kaydet') }}</button>
    </template>
  </Modal>
</template>
