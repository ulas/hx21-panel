<script setup>
import { computed, reactive, ref } from 'vue';
import { Globe, Cpu, MonitorSmartphone, Wifi, ArrowDown, ArrowUp, Thermometer, Gauge, Router } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { app } from '../lib/store';
import { usePoll, bytes, rate, duration, pct, bandLabel } from '../lib/util';
import UChart from '../ui/UChart.vue';
import { S, startSampler } from '../lib/samples';
import { onMounted, toRaw } from 'vue';
import Busy from '../ui/Busy.vue';
import OverviewAsus from './OverviewAsus.vue';
import { ui } from '../lib/ui';

const s = ref(null), err = ref('');
const hist = reactive({ rx: [], tx: [] });
const cur = reactive({ rx: 0, tx: 0, cpu: 0 });
let prev = null;

usePoll(async () => {
  try {
    const d = await hx('status');
    err.value = '';
    if (prev && d.wan?.stats && prev.wan?.stats) {
      const dt = Math.max(1, d.time - prev.time);
      cur.rx = Math.max(0, (d.wan.stats.rx - prev.wan.stats.rx) / dt);
      cur.tx = Math.max(0, (d.wan.stats.tx - prev.wan.stats.tx) / dt);
      hist.rx.push(cur.rx); hist.tx.push(cur.tx);
      if (hist.rx.length > 60) { hist.rx.shift(); hist.tx.shift(); }
    }
    if (prev) {
      const dT = d.cpu.total - prev.cpu.total, dI = d.cpu.idle - prev.cpu.idle;
      cur.cpu = dT > 0 ? Math.round(100 * (1 - dI / dT)) : 0;
    }
    if (d.rollback?.pending && !app.rollback.open) Object.assign(app.rollback, { pending: true, seconds: d.rollback.seconds, open: true });
    prev = d; s.value = d;
  } catch (e) { err.value = e.message; throw e; }
}, 5000);   // 5 sn: hx21.status her çağrıda df çalıştırıyor; 2 sn yerine 5 sn router işlemci yükünü düşürür

onMounted(startSampler);
const wanDev = computed(() => S.named.find((n) => n.key === 'wan')?.dev);
function wanData() {
  const t = toRaw(S.t), h = wanDev.value && toRaw(S.net[wanDev.value]);
  const b = (a) => (a || t.map(() => null)).map((v) => (v == null ? null : v * 8));
  return [t, b(h?.rx), b(h?.tx)];
}
const memUsed = computed(() => s.value ? s.value.mem.total - s.value.mem.available : 0);
const maxTemp = computed(() => s.value?.temps?.length ? Math.max(...s.value.temps.map((t) => t.celsius)) : null);
const mhz = (k) => (k ? `${Math.round(k / 1000)} MHz` : '—');
</script>

<template>
  <h1 v-if="ui.layout === 'asus'" class="sr-only">{{ $t('Genel Bakış') }}</h1>
  <div v-else class="page-head"><div><h1>{{ $t('Genel Bakış') }}</h1><p>{{ s?.board.release }}</p></div></div>
  <Busy :loading="!s" :error="!s ? err : ''">
    <OverviewAsus v-if="ui.layout === 'asus'" :s="s" :cur="cur" />
    <div v-else class="stack">
      <div class="topo" :aria-label="$t('Bağlantı şeması')">
        <router-link to="/network/internet" class="topo-node" style="color:inherit;text-decoration:none">
          <div class="topo-ico" :class="s.wan?.up ? 'ok' : ''"><Globe /></div><b>{{ $t('İnternet') }}</b><small>{{ s.wan?.up ? (s.wan.ipv4 || $t('bağlı')) : $t('bağlı değil') }}</small>
        </router-link>
        <div class="topo-link" :class="{ ok: s.wan?.up }"><span v-if="s.wan?.up">↓ {{ rate(cur.rx) }}</span></div>
        <div class="topo-node"><div class="topo-ico dark"><Router /></div><b>{{ s.board.hostname }}</b><small>{{ s.lan?.ipv4?.split('/')[0] }}</small></div>
        <div class="topo-link ok"><span>{{ s.wifi.filter((w) => w.up && !w.disabled).length }} {{ $t('Wi-Fi bandı') }}</span></div>
        <router-link to="/status/clients" class="topo-node" style="color:inherit;text-decoration:none">
          <div class="topo-ico ok"><MonitorSmartphone /></div><b>{{ s.clients.total }} cihaz</b><small>{{ s.clients.wifi }} kablosuz</small>
        </router-link>
      </div>
      <div class="grid g4">
        <div class="panel">
          <div class="stat-label">{{ $t('İnternet') }}</div>
          <div class="row" style="margin-top:6px"><span class="dot" :class="s.wan?.up ? 'ok' : 'off'" /><span class="big">{{ s.wan?.up ? $t('Bağlı') : $t('Bağlı değil') }}</span></div>
          <div class="muted small" style="margin-top:4px">{{ s.wan?.ipv4 || '—' }} · {{ s.wan?.proto?.toUpperCase() }}</div>
        </div>
        <div class="panel">
          <div class="stat-label">{{ $t('İndirme / Yükleme') }}</div>
          <div class="big" style="margin-top:6px"><ArrowDown style="width:18px;height:18px;color:var(--sage)" /> {{ rate(cur.rx) }}</div>
          <div class="muted small" style="margin-top:4px"><ArrowUp style="width:12px;height:12px" /> {{ rate(cur.tx) }}</div>
        </div>
        <div class="panel">
          <div class="stat-label">{{ $t('Cihazlar') }}</div>
          <div class="big" style="margin-top:6px">{{ s.clients.total }}</div>
          <div class="muted small" style="margin-top:4px">{{ s.clients.wifi }} {{ $t('kablosuz ·') }} <router-link to="/status/clients">listele</router-link></div>
        </div>
        <div class="panel">
          <div class="stat-label">{{ $t('Çalışma süresi') }}</div>
          <div class="big" style="margin-top:6px">{{ duration(s.uptime) }}</div>
          <div class="muted small" style="margin-top:4px">{{ $t('yük') }} {{ s.load.map((x) => x.toFixed(2)).join(' · ') }}</div>
        </div>
      </div>

      <div class="panel">
        <UChart :title="$t('İnternet trafiği')" unit="bps" :height="190" :tick="S.tick" :data="wanData"
          :series="[{ label: $t('İndirme'), color: 'var(--chart-1)' }, { label: $t('Yükleme'), color: 'var(--chart-2)' }]" />
      </div>

      <div class="grid g3">
        <div class="panel">
          <div class="panel-h"><span class="ico"><Cpu /></span><h2>{{ $t('Sistem') }}</h2></div>
          <div class="stack">
            <div><div class="row small"><span>{{ $t('İşlemci (') }}{{ s.cpus }} {{ $t('çekirdek)') }}</span><b class="right">%{{ cur.cpu }}</b></div><div class="bar" :class="{ hot: cur.cpu > 85 }" style="margin-top:6px"><i :style="{ width: cur.cpu + '%' }" /></div></div>
            <div><div class="row small"><span>{{ $t('Bellek') }}</span><b class="right">{{ bytes(memUsed) }} / {{ bytes(s.mem.total) }}</b></div><div class="bar" :class="{ hot: pct(memUsed, s.mem.total) > 85 }" style="margin-top:6px"><i :style="{ width: pct(memUsed, s.mem.total) + '%' }" /></div></div>
            <div v-for="d in s.disk" :key="d.mount"><div class="row small"><span>{{ $t('Depolama') }} {{ d.mount }}</span><b class="right">{{ bytes(d.used) }} / {{ bytes(d.total) }}</b></div><div class="bar" style="margin-top:6px"><i :style="{ width: pct(d.used, d.total) + '%' }" /></div></div>
            <div><div class="row small"><span>{{ $t('Bağlantı takibi') }}</span><b class="right">{{ s.conntrack.count }} / {{ s.conntrack.max }}</b></div><div class="bar" style="margin-top:6px"><i :style="{ width: pct(s.conntrack.count, s.conntrack.max) + '%' }" /></div></div>
          </div>
        </div>
        <div class="panel">
          <div class="panel-h"><span class="ico"><Globe /></span><h2>{{ $t('İnternet') }}</h2><router-link class="right small" to="/network/internet">ayarlar</router-link></div>
          <dl class="kv">
            <dt>{{ $t('Tür') }}</dt><dd>{{ s.wan?.proto || '—' }}</dd>
            <dt>IPv4</dt><dd>{{ s.wan?.ipv4 || '—' }}</dd>
            <dt>{{ $t('Ağ geçidi') }}</dt><dd>{{ s.wan?.gateway || '—' }}</dd>
            <dt>DNS</dt><dd>{{ s.wan?.dns?.join(', ') || '—' }}</dd>
            <dt>IPv6</dt><dd>{{ s.wan?.ipv6 || '—' }}</dd>
            <dt>{{ $t('Bağlantı süresi') }}</dt><dd>{{ s.wan?.up ? duration(s.wan.uptime) : '—' }}</dd>
            <dt>{{ $t('Toplam') }}</dt><dd>↓ {{ bytes(s.wan?.stats?.rx) }} · ↑ {{ bytes(s.wan?.stats?.tx) }}</dd>
          </dl>
        </div>
        <div class="panel" v-if="s.wifi.length">
          <div class="panel-h"><span class="ico"><Wifi /></span><h2>{{ $t('Kablosuz') }}</h2><router-link class="right small" to="/wireless/wifi">ayarlar</router-link></div>
          <div class="stack">
            <div v-for="w in s.wifi" :key="w.name" class="row">
              <span class="dot" :class="w.up && !w.disabled ? 'ok' : 'off'" />
              <div class="grow"><b>{{ w.ssid || '—' }}</b><div class="small muted">{{ bandLabel(w.band) }} {{ $t('· kanal') }} {{ w.channel }}</div></div>
              <span class="badge" :class="w.up && !w.disabled ? 'ok' : 'off'">{{ w.disabled ? $t('Kapalı') : w.up ? $t('Açık') : $t('Hazırlanıyor') }}</span>
            </div>
          </div>
        </div>
        <div class="panel">
          <div class="panel-h"><span class="ico"><Gauge /></span><h2>{{ $t('Donanım') }}</h2><router-link class="right small" to="/system/power">enerji</router-link></div>
          <dl class="kv">
            <dt>{{ $t('Çekirdek') }}</dt><dd>{{ s.board.kernel }}</dd>
            <dt v-if="s.cpufreq">CPU frekansı</dt><dd v-if="s.cpufreq">{{ mhz(s.cpufreq.cur) }} <span class="muted">({{ s.cpufreq.governor }})</span></dd>
            <template v-for="t in s.temps" :key="t.name"><dt><Thermometer style="width:12px;height:12px" /> {{ t.name }}</dt><dd>{{ t.celsius.toFixed(1) }} °C</dd></template>
            <dt v-if="!s.temps.length">{{ $t('Sıcaklık') }}</dt><dd v-if="!s.temps.length" class="muted">{{ $t('sensör yok') }}</dd>
          </dl>
        </div>
      </div>
    </div>
  </Busy>
</template>
