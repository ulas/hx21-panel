<script setup>
// ASUS düzeninde Genel Bakış: ASUSWRT "Network Map" yerleşimi (demoui.asus.com ölçüleri).
// Solda yuvarlak ikonlu kutular (İnternet → yönlendirici → istemciler / depolama), çizgilerle bağlı;
// sağda 320 px "Sistem durumu" paneli. Bir kutuya tıklanınca panel o kutunun ayrıntısını gösterir (ASUS'taki gibi).
import { computed, ref, watch } from 'vue';
import { Globe, Router, MonitorSmartphone, HardDrive } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { bytes, rate, duration, pct, bandLabel } from '../lib/util';
import Tabs from '../ui/Tabs.vue';

const props = defineProps({ s: Object, cur: Object });
const sel = ref('router'), rtab = ref('wifi');
const clients = ref(null), cErr = ref('');
const memUsed = computed(() => props.s.mem.total - props.s.mem.available);
const disks = computed(() => (props.s.disk || []).filter((d) => d.mount !== '/' && d.mount !== '/overlay' && d.mount !== '/rom'));
const disk0 = computed(() => disks.value[0] || null);
const wifiOn = computed(() => props.s.wifi.filter((w) => w.up && !w.disabled).length);

async function loadClients() {
  try { clients.value = (await hx('clients')).clients.filter((c) => c.online); cErr.value = ''; }
  catch (e) { cErr.value = e.message; }
}
watch(sel, (v) => { if (v === 'clients') loadClients(); });
</script>

<template>
  <div class="nm">
    <div class="nm-map" :aria-label="$t('Bağlantı şeması')">
      <button type="button" class="nm-node wide" :class="{ on: sel === 'internet' }" :aria-pressed="sel === 'internet'" @click="sel = 'internet'">
        <span class="nm-ring" :class="{ off: !s.wan?.up }"><Globe /></span>
        <span class="nm-txt">
          <span>{{ $t('İnternet durumu') }}:</span><b class="nm-big">{{ s.wan?.up ? $t('Bağlı') : $t('Bağlı değil') }}</b>
          <span>WAN IP: <b>{{ s.wan?.ipv4 || '—' }}</b></span>
          <span>{{ $t('Tür') }}: <b>{{ s.wan?.proto?.toUpperCase() || '—' }}</b></span>
        </span>
      </button>
      <div class="nm-v" />
      <button type="button" class="nm-node wide" :class="{ on: sel === 'router' }" :aria-pressed="sel === 'router'" @click="sel = 'router'">
        <span class="nm-ring"><Router /></span>
        <span class="nm-txt">
          <span>{{ s.board.hostname }}</span><b class="nm-big">{{ s.lan?.ipv4?.split('/')[0] || '—' }}</b>
          <span>{{ wifiOn }} {{ $t('Wi-Fi bandı') }}</span>
        </span>
      </button>
      <div class="nm-t"><i /></div>
      <div class="nm-pair">
        <div class="nm-node tall" :class="{ on: sel === 'clients' }">
          <button type="button" class="nm-hit" :aria-pressed="sel === 'clients'" :aria-label="$t('İstemciler')" @click="sel = 'clients'" />
          <span class="nm-ring"><MonitorSmartphone /></span>
          <span>{{ $t('İstemciler') }}: <b class="nm-num">{{ s.clients.total }}</b></span>
          <span class="small">{{ s.clients.wifi }} {{ $t('kablosuz') }}</span>
          <button type="button" class="btn btn-primary btn-sm nm-btn" @click="sel = 'clients'">{{ $t('Listeyi göster') }}</button>
        </div>
        <div class="nm-node tall" :class="{ on: sel === 'storage' }">
          <button type="button" class="nm-hit" :aria-pressed="sel === 'storage'" :aria-label="$t('Depolama')" @click="sel = 'storage'" />
          <span class="nm-ring" :class="{ off: !disk0 }"><HardDrive /></span>
          <b>{{ $t('Depolama') }}</b>
          <template v-if="disk0">
            <span class="small">{{ disk0.mount }}</span>
            <span class="nm-bar" role="img" :aria-label="`${pct(disk0.used, disk0.total)}%`"><i :style="{ width: pct(disk0.used, disk0.total) + '%' }" /></span>
            <span class="small">{{ bytes(disk0.used) }} / {{ bytes(disk0.total) }}</span>
          </template>
          <span v-else class="small">{{ $t('Aygıt yok') }}</span>
        </div>
      </div>
    </div>

    <section class="nm-side" :aria-label="$t('Sistem durumu')">
      <h2 class="nm-title">{{ sel === 'internet' ? $t('İnternet durumu') : sel === 'clients' ? $t('İstemci durumu') : sel === 'storage' ? $t('Depolama') : $t('Sistem durumu') }}</h2>
      <div class="nm-body">
        <template v-if="sel === 'router'">
          <Tabs v-model="rtab" :tabs="[['wifi', $t('Kablosuz')], ['status', $t('Durum')]]" />
          <template v-if="rtab === 'wifi'">
            <div v-if="!s.wifi.length" class="nm-sec muted small">{{ $t('Kablosuz aygıt yok') }}</div>
            <div v-for="w in s.wifi" :key="w.name" class="nm-sec">
              <h3>{{ bandLabel(w.band) }}</h3>
              <div class="nm-f"><span>{{ $t('Ağ adı (SSID)') }}</span><b>{{ w.ssid || '—' }}</b></div>
              <div class="nm-f"><span>{{ $t('Kanal') }}</span><b>{{ w.channel || $t('otomatik') }}</b></div>
              <div class="nm-f"><span>{{ $t('Durum') }}</span><b>{{ w.disabled ? $t('Kapalı') : w.up ? $t('Açık') : $t('Hazırlanıyor') }}</b></div>
            </div>
            <div class="nm-act"><router-link class="btn btn-primary btn-sm" to="/wireless/wifi">{{ $t('Kablosuz ayarları') }}</router-link></div>
          </template>
          <template v-else>
            <div class="nm-sec">
              <h3>{{ $t('İşlemci') }}</h3>
              <div class="nm-f"><span>{{ s.cpus }} {{ $t('çekirdek') }}</span><b>%{{ cur.cpu }}</b></div>
              <span class="nm-bar"><i :style="{ width: cur.cpu + '%' }" /></span>
            </div>
            <div class="nm-sec">
              <h3>{{ $t('Bellek') }}</h3>
              <div class="nm-f"><span>{{ bytes(memUsed) }} / {{ bytes(s.mem.total) }}</span><b>%{{ pct(memUsed, s.mem.total) }}</b></div>
              <span class="nm-bar"><i :style="{ width: pct(memUsed, s.mem.total) + '%' }" /></span>
            </div>
            <div class="nm-sec">
              <div class="nm-f"><span>{{ $t('Çalışma süresi') }}</span><b>{{ duration(s.uptime) }}</b></div>
              <div class="nm-f"><span>{{ $t('yük') }}</span><b>{{ s.load.map((x) => x.toFixed(2)).join(' · ') }}</b></div>
              <div class="nm-f"><span>{{ $t('Bağlantı takibi') }}</span><b>{{ s.conntrack.count }} / {{ s.conntrack.max }}</b></div>
              <div v-for="t in s.temps" :key="t.name" class="nm-f"><span>{{ t.name }}</span><b>{{ t.celsius.toFixed(1) }} °C</b></div>
            </div>
          </template>
        </template>

        <template v-else-if="sel === 'internet'">
          <div class="nm-sec">
            <div class="nm-f"><span>{{ $t('Bağlantı') }}</span><b>{{ s.wan?.up ? $t('Bağlı') : $t('Bağlı değil') }}</b></div>
            <div class="nm-f"><span>{{ $t('Tür') }}</span><b>{{ s.wan?.proto || '—' }}</b></div>
            <div class="nm-f"><span>IPv4</span><b>{{ s.wan?.ipv4 || '—' }}</b></div>
            <div class="nm-f"><span>{{ $t('Ağ geçidi') }}</span><b>{{ s.wan?.gateway || '—' }}</b></div>
            <div class="nm-f"><span>DNS</span><b>{{ s.wan?.dns?.join(', ') || '—' }}</b></div>
            <div class="nm-f"><span>IPv6</span><b>{{ s.wan?.ipv6 || '—' }}</b></div>
            <div class="nm-f"><span>{{ $t('Bağlantı süresi') }}</span><b>{{ s.wan?.up ? duration(s.wan.uptime) : '—' }}</b></div>
            <div class="nm-f"><span>{{ $t('İndirme / Yükleme') }}</span><b>↓ {{ rate(cur.rx) }} · ↑ {{ rate(cur.tx) }}</b></div>
            <div class="nm-f"><span>{{ $t('Toplam') }}</span><b>↓ {{ bytes(s.wan?.stats?.rx) }} · ↑ {{ bytes(s.wan?.stats?.tx) }}</b></div>
          </div>
          <div class="nm-act"><router-link class="btn btn-primary btn-sm" to="/network/internet">{{ $t('İnternet ayarları') }}</router-link></div>
        </template>

        <template v-else-if="sel === 'clients'">
          <div v-if="cErr" class="nm-sec small">{{ cErr }}</div>
          <div v-else-if="!clients" class="nm-sec muted small">{{ $t('Yükleniyor…') }}</div>
          <div v-else-if="!clients.length" class="nm-sec muted small">{{ $t('Bağlı cihaz yok') }}</div>
          <ul v-else class="nm-list">
            <li v-for="c in clients" :key="c.mac"><b>{{ c.name || c.ip || c.mac }}</b><span>{{ c.ip || '—' }} · {{ c.wifi ? $t('kablosuz') : $t('kablolu') }}</span></li>
          </ul>
          <div class="nm-act"><router-link class="btn btn-primary btn-sm" to="/status/clients">{{ $t('Cihazlar') }}</router-link></div>
        </template>

        <template v-else>
          <div v-if="!disks.length" class="nm-sec muted small">{{ $t('Aygıt yok') }}</div>
          <div v-for="d in disks" :key="d.mount" class="nm-sec">
            <h3>{{ d.mount }}</h3>
            <div class="nm-f"><span>{{ bytes(d.used) }} / {{ bytes(d.total) }}</span><b>%{{ pct(d.used, d.total) }}</b></div>
            <span class="nm-bar"><i :style="{ width: pct(d.used, d.total) + '%' }" /></span>
          </div>
          <div class="nm-act"><router-link class="btn btn-primary btn-sm" to="/status/storage">{{ $t('Depolama') }}</router-link></div>
        </template>
      </div>
    </section>
  </div>
</template>

<style>
/* ölçüler: NM_table kutuları 147 + 194 px (sol yuvarlak 10 px), yükseklik 140–150 px, ikon 95 px halka; alt kutular 147/159 × 348 px;
   sağ panel 320 px, başlık 36 px (üst köşeler 10 px), gövde alt köşeleri 10 px */
.nm { display: flex; gap: 24px; justify-content: space-between; align-items: flex-start; padding: 4px 4px 4px 20px; }
.nm-map { width: 341px; flex: none; display: flex; flex-direction: column; align-items: stretch; }
.nm-node { position: relative; display: flex; align-items: center; gap: 0; border: 1px solid var(--divider); border-radius: 10px; background: var(--bg); color: var(--ink);
  font: inherit; text-align: left; cursor: pointer; }
.nm-node.wide { min-height: 140px; }
.nm-node.wide .nm-ring { margin: 0 26px 0 24px; }
.nm-node:hover, .nm-node.on { border-color: var(--primary); box-shadow: 0 0 0 1px var(--primary); }
.nm-node:focus-visible, .nm-hit:focus-visible { outline: 2px solid var(--sage); outline-offset: 2px; }
.nm-ring { width: 92px; height: 92px; flex: none; border-radius: 50%; display: grid; place-items: center; border: 5px solid var(--divider);
  background: radial-gradient(circle at 35% 30%, color-mix(in srgb, var(--primary) 70%, white) 0%, var(--primary) 65%); color: var(--on-primary);
  box-shadow: 0 2px 6px rgb(0 0 0 / .25), inset 0 -3px 6px rgb(0 0 0 / .2); }
.nm-ring.off { background: radial-gradient(circle at 35% 30%, var(--surface), var(--muted)); color: var(--muted-fg); }
.nm-ring svg { width: 40px; height: 40px; }
.nm-txt { display: flex; flex-direction: column; gap: 3px; font-size: 13px; min-width: 0; padding-right: 10px; }
.nm-txt b { overflow-wrap: anywhere; }
.nm-big { font-size: 15px; }
.nm-v { width: 3px; height: 35px; margin: 0 auto; background: var(--divider); }
.nm-t { position: relative; height: 40px; }
.nm-t::before { content: ""; position: absolute; left: calc(50% - 1.5px); top: 0; width: 3px; height: 20px; background: var(--divider); }
.nm-t i { position: absolute; left: 73px; right: 79px; top: 19px; height: 21px; border: 3px solid var(--divider); border-bottom: 0; }
.nm-pair { display: flex; justify-content: space-between; }
.nm-node.tall { flex-direction: column; justify-content: flex-start; gap: 8px; min-height: 300px; padding: 18px 8px; text-align: center; font-size: 13px; }
.nm-node.tall:first-child { width: 147px; }
.nm-node.tall:last-child { width: 159px; }
.nm-hit { position: absolute; inset: 0; border: 0; background: transparent; border-radius: 10px; cursor: pointer; }
.nm-btn { position: relative; margin-top: 8px; }
.nm-num { color: var(--sage-strong); font-size: 15px; }
.nm-bar { display: block; width: 100%; height: 10px; background: var(--muted); border: 1px solid var(--divider); }
.nm-bar i { display: block; height: 100%; background: var(--primary); }
.nm-side { width: 320px; flex: none; }
.nm-title { height: 36px; display: flex; align-items: center; justify-content: center; margin: 0; border-radius: 10px 10px 0 0; font-size: 14px; font-weight: 700;
  background: linear-gradient(var(--menu-hover), var(--menu-bg)); color: var(--menu-strong); border: 1px solid var(--menu-border); border-bottom: 0; }
.nm-body { background: var(--bg); border: 1px solid var(--divider); border-top: 0; border-radius: 0 0 10px 10px; padding: 10px; display: flex; flex-direction: column; gap: 10px; }
.nm-sec { background: var(--surface); border: 1px solid var(--divider); padding: 10px 12px; display: flex; flex-direction: column; gap: 6px; }
.nm-sec h3 { margin: 0 0 2px; padding-left: 8px; border-left: 4px solid var(--primary); font-size: 13px; font-weight: 700; }
.nm-f { display: flex; justify-content: space-between; gap: 10px; font-size: 12.5px; }
.nm-f span { color: var(--muted-fg); }
.nm-f b { text-align: right; overflow-wrap: anywhere; min-width: 0; }
.nm-act { display: flex; justify-content: center; }
.nm-list { list-style: none; margin: 0; padding: 0; background: var(--surface); border: 1px solid var(--divider); max-height: 420px; overflow-y: auto; }
.nm-list li { display: flex; flex-direction: column; padding: 7px 12px; border-top: 1px solid var(--divider); font-size: 12.5px; }
.nm-list li:first-child { border-top: 0; }
.nm-list li span { color: var(--muted-fg); }
@media (max-width: 1000px) {
  .nm { flex-direction: column; align-items: center; padding: 0; }
  .nm-side { width: 100%; max-width: 420px; }
}
@media (max-width: 400px) {
  .nm-map { width: 100%; }
  .nm-node.wide .nm-ring { margin: 0 14px 0 12px; width: 72px; height: 72px; }
  .nm-node.tall:first-child, .nm-node.tall:last-child { width: calc(50% - 8px); }
  .nm-t i { left: 25%; right: 25%; }
}
</style>
