<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { EthernetPort } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { usePoll, bytes, rate } from '../lib/util';
import Busy from '../ui/Busy.vue';

const ports = ref(null), err = ref('');
let prev = null, prevT = 0;
const now = ref({});
usePoll(async () => {
  try {
    const list = (await hx('ports')).ports.sort((a, b) => isWan(b) - isWan(a));
    const t = Date.now() / 1000, r = {};
    if (prev) for (const p of list) { const o = prev[p.name]; if (o) r[p.name] = { rx: Math.max(0, (p.stats.rx - o.rx) / (t - prevT)), tx: Math.max(0, (p.stats.tx - o.tx) / (t - prevT)) }; }
    prev = Object.fromEntries(list.map((p) => [p.name, p.stats])); prevT = t; now.value = r;
    ports.value = list; err.value = '';
  } catch (e) { err.value = e.message; throw e; }
}, 4000);
function tip(p) {
  const n = now.value[p.name];
  return [
    `${p.name.toUpperCase()} · ${isWan(p) ? $t('İnternet (WAN)') : $t('Yerel ağ')}`,
    $t('Durum: {0}', p.carrier ? $t('Bağlı') : $t('Kablo takılı değil')),
    p.carrier ? $t('Hız: {0}{1}', speed(p.speed), /F$/.test(p.speed || '') ? ' ' + $t('· tam çift yönlü') + '' : '') : '',
    $t('Ağ: {0}{1}', p.networks?.join(', ') || '—', p.bridge ? ` (${p.bridge})` : ''),
    n ? $t('Anlık alınan: {0}', rate(n.rx)) : '', n ? $t('Anlık gönderilen: {0}', rate(n.tx)) : '',
    $t('Toplam alınan: {0}', bytes(p.stats.rx)), $t('Toplam gönderilen: {0}', bytes(p.stats.tx)),
    p.mac ? `MAC: ${p.mac}` : '',
  ].filter(Boolean).join('\n');
}
const isWan = (p) => p.networks?.some((n) => n.startsWith('wan')) || p.name === 'wan';
function speed(s) {
  if (!s || s.startsWith('-')) return $t('bağlı değil');
  const m = /^(\d+)([FH])?/.exec(s);
  if (!m) return s;
  const v = Number(m[1]);
  return (v >= 1000 ? `${v / 1000} Gbit/s` : `${v} Mbit/s`) + (m[2] === 'H' ? ' ' + $t('(yarı)') + '' : '');
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Portlar') }}</h1><p>{{ $t('Fiziksel Ethernet portlarının bağlantı durumu ve hızı.') }}</p></div></div>
  <Busy :loading="!ports" :error="!ports ? err : ''">
    <div class="card" style="margin-bottom:14px">
      <div class="card-h"><h2>{{ $t('Arka panel') }}</h2>
        <span class="right legend"><span><i class="lg on" />{{ $t('Bağlı') }}</span><span><i class="lg" />{{ $t('Boş') }}</span></span></div>
      <div class="card-b">
        <div class="rear" role="list" :aria-label="$t('Arka panel')">
          <div v-for="p in ports" :key="p.name" class="rj" :class="{ up: p.carrier, wan: isWan(p) }" role="listitem" tabindex="0" :data-tip="tip(p)" data-tip-rich data-tip-pos="below">
            <div class="rj-name">{{ isWan(p) ? 'WAN' : p.name.toUpperCase() }}</div>
            <div class="rj-sock"><span class="rj-led" /><span class="rj-hole"><i /></span></div>
            <div class="rj-sp">{{ p.carrier ? speed(p.speed) : '—' }}</div>
          </div>
        </div>
      </div>
    </div>
    <div class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th>Port</th><th>{{ $t('Durum') }}</th><th>{{ $t('Hız') }}</th><th>{{ $t('Ağ') }}</th><th>{{ $t('Alınan') }}</th><th>{{ $t('Gönderilen') }}</th><th>MAC</th></tr></thead>
        <tbody>
          <tr v-for="p in ports" :key="p.name">
            <td><b>{{ p.name }}</b></td>
            <td><span class="badge" :class="p.carrier ? 'ok' : ''">{{ p.carrier ? $t('Bağlı') : $t('Boş') }}</span></td>
            <td>{{ p.carrier ? speed(p.speed) : '—' }}</td>
            <td>{{ p.networks?.join(', ') || '—' }}<span v-if="p.bridge" class="muted small"> ({{ p.bridge }})</span></td>
            <td>{{ bytes(p.stats.rx) }}</td><td>{{ bytes(p.stats.tx) }}</td><td class="mono small">{{ p.mac || '—' }}</td>
          </tr>
        </tbody>
      </table>
    </div>
  </Busy>
</template>

<style>
/* GL.iNet tarzı cihaz arka paneli */
.rear { display: inline-flex; gap: 14px; padding: 16px 20px 12px; border-radius: 10px; background: var(--device-bg); box-shadow: inset 0 1px 0 rgb(255 255 255 / .06); flex-wrap: wrap; }
.rj { width: 74px; display: flex; flex-direction: column; align-items: center; gap: 6px; border-radius: 8px; padding: 4px 2px; cursor: default; outline: none; }
.rj:hover, .rj:focus-visible { background: rgb(255 255 255 / .06); }
.rj:focus-visible { box-shadow: 0 0 0 2px var(--device-led); }
.rj-name { font-size: 11.5px; font-weight: 700; letter-spacing: .05em; color: var(--device-fg); }
.rj.wan .rj-name { color: #869CF9; }
.rj-sock { position: relative; width: 50px; height: 42px; border-radius: 5px; background: #3C3C5A; display: grid; place-items: end center; padding-bottom: 6px; }
.rj-hole { width: 38px; height: 26px; background: #0A0A14; border-radius: 3px; position: relative; display: block; }
.rj-hole i { position: absolute; left: 50%; top: -6px; width: 16px; height: 7px; margin-left: -8px; background: #0A0A14; border-radius: 2px 2px 0 0; }
.rj-led { position: absolute; top: 4px; right: 5px; width: 7px; height: 7px; border-radius: 50%; background: #555557; }
.rj.up .rj-sock { background: #007A6F; }
.rj.up .rj-led { background: var(--device-led); box-shadow: 0 0 6px var(--device-led); }
.rj.wan.up .rj-sock { background: #4665DE; }
.rj.wan.up .rj-led { background: #B9C6FC; box-shadow: 0 0 6px #B9C6FC; }
.rj-sp { font-size: 11.5px; color: var(--device-fg); white-space: nowrap; }
.legend .lg { display: inline-block; width: 10px; height: 10px; border-radius: 3px; background: #555557; margin-right: 6px; vertical-align: -1px; }
.legend .lg.on { background: var(--success-dot); }
</style>
