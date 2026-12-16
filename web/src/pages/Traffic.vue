<script setup>
import { computed, ref, toRaw, onMounted } from 'vue';
import { S, startSampler } from '../lib/samples';
import { rate, bytes } from '../lib/util';
import UChart from '../ui/UChart.vue';
import Busy from '../ui/Busy.vue';

onMounted(startSampler);
const sel = ref('');
const list = computed(() => S.named);
const cur = computed(() => list.value.find((x) => x.key === sel.value) || list.value[0]);
const last = (a) => (a && a.length ? a[a.length - 1] : null);
const bits = (a) => (a || []).map((v) => (v == null ? null : v * 8));
function data() {
  const h = cur.value ? toRaw(S.net[cur.value.dev]) : null;
  const t = toRaw(S.t);
  return [t, h ? bits(h.rx) : t.map(() => null), h ? bits(h.tx) : t.map(() => null)];
}
const ready = computed(() => S.named.length > 0);
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Anlık Trafik') }}</h1><p>Arabirim başına gerçek zamanlı hız. Veri 2 sn'de bir alınır; panel açık kaldıkça 1 saate kadar birikir.</p></div></div>
  <Busy :loading="!ready" :error="!ready ? S.error : ''">
    <div class="stack" v-if="cur">
      <div class="seg" role="tablist" :aria-label="$t('Arabirim')">
        <button v-for="n in list" :key="n.key" role="tab" :aria-selected="cur.key === n.key" :class="{ on: cur.key === n.key }" @click="sel = n.key"
          :title="`${n.label}${n.sub ? ' · ' + n.sub : ''} (${n.dev})`">{{ $t(n.label) }}<span v-if="n.sub && n.key.startsWith('wifi')" class="small muted"> · {{ n.sub }}</span></button>
      </div>
      <div class="panel">
        <UChart :key="cur.key" :title="$t(cur.label)" unit="bps" :height="260" :tick="S.tick" :data="data"
          :series="cur.key === 'wan' ? [{ label: $t('İndirme'), color: 'var(--chart-1)' }, { label: $t('Yükleme'), color: 'var(--chart-2)' }] : [{ label: $t('Alınan'), color: 'var(--chart-1)' }, { label: $t('Gönderilen'), color: 'var(--chart-2)' }]" />
      </div>
      <div class="tbl-wrap">
        <table class="tbl">
          <thead><tr><th>{{ $t('Arabirim') }}</th><th>{{ $t('Alınan (anlık)') }}</th><th>{{ $t('Gönderilen (anlık)') }}</th><th>{{ $t('Toplam alınan') }}</th><th>{{ $t('Toplam gönderilen') }}</th></tr></thead>
          <tbody>
            <tr v-for="n in list" :key="n.key" @click="sel = n.key" :class="{ sel: cur.key === n.key }" style="cursor:pointer" :title="$t('Cihaz: {0}', n.dev)">
              <td><b>{{ $t(n.label) }}</b><div class="small muted">{{ n.sub }} · {{ n.dev }}</div></td>
              <td>{{ rate(last(S.net[n.dev]?.rx)) }}</td><td>{{ rate(last(S.net[n.dev]?.tx)) }}</td>
              <td>{{ bytes(S.totals[n.dev]?.rx) }}</td><td>{{ bytes(S.totals[n.dev]?.tx) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
  </Busy>
</template>
