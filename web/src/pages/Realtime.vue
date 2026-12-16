<script setup>
import { t as $t } from '../lib/i18n';
import { computed, onMounted, onUnmounted, ref, toRaw, watch } from 'vue';
import { S, startSampler } from '../lib/samples';
import { app } from '../lib/store';
import { bandLabel } from '../lib/util';
import Tabs from '../ui/Tabs.vue';
import UChart from '../ui/UChart.vue';

onMounted(startSampler);
const tab = ref('load');
const tabs = computed(() => [['load', $t('Yük')], ['cpu', $t('İşlemci ve bellek')], ['conn', $t('Bağlantılar')], ...(app.caps?.wifi ? [['wifi', $t('Kablosuz')]] : [])]);
watch(tab, (t) => { S.wifiOn = t === 'wifi'; }, { immediate: true });
onUnmounted(() => { S.wifiOn = false; });

const raw = (a) => toRaw(a);
const dLoad = () => [raw(S.t), raw(S.sys.load1), raw(S.sys.load5), raw(S.sys.load15)];
const dCpu = () => [raw(S.t), raw(S.sys.cpu), raw(S.sys.mem)];
const dCt = () => [raw(S.t), raw(S.sys.ct)];
const wl = computed(() => Object.entries(S.wifi).map(([k, v]) => ({ ifname: k, ...v.info })));
const dWifi = (k) => () => { const h = S.wifi[k]; return [raw(h.t), raw(h.sig), raw(h.noise)]; };
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Gerçek Zamanlı Grafikler') }}</h1><p>2 sn'de bir örneklenir; panel açık kaldıkça 1 saate kadar geçmiş birikir. Grafiğin üzerine gelince o anki değerler görünür.</p></div></div>
  <Tabs v-model="tab" :tabs="tabs" />
  <div v-if="tab === 'load'" class="panel">
    <UChart :title="$t('Sistem yükü')" unit="load" :height="280" :tick="S.tick" :data="dLoad"
      :series="[{ label: $t('1 dk ort.'), color: 'var(--chart-1)' }, { label: $t('5 dk ort.'), color: 'var(--chart-2)', fill: false }, { label: $t('15 dk ort.'), color: 'var(--chart-3)', fill: false }]">
      <template #legend><span class="small muted right" v-if="S.last">Yük, çalışmayı bekleyen işlem sayısıdır; çekirdek sayısının altında kalması iyidir.</span></template>
    </UChart>
  </div>
  <div v-if="tab === 'cpu'" class="panel">
    <UChart :title="$t('İşlemci ve bellek kullanımı')" unit="pct" :height="280" :tick="S.tick" :data="dCpu"
      :series="[{ label: $t('İşlemci'), color: 'var(--chart-1)' }, { label: $t('Bellek'), color: 'var(--chart-2)' }]" />
  </div>
  <div v-if="tab === 'conn'" class="panel">
    <UChart :title="$t('İzlenen bağlantılar')" unit="count" :height="280" :tick="S.tick" :data="dCt" :series="[{ label: $t('Bağlantı'), color: 'var(--chart-1)' }]">
      <template #legend><span class="small muted" v-if="S.last">{{ $t('sınır') }} {{ S.last.conntrack.max.toLocaleString('tr-TR') }}</span></template>
    </UChart>
  </div>
  <div v-if="tab === 'wifi'" class="stack">
    <div v-for="i in wl" :key="i.ifname" class="panel">
      <UChart :title="`${i.ssid || i.ifname} · ${bandLabel(i.band)}`" unit="dbm" :height="220" :tick="S.tick" :data="dWifi(i.ifname)"
        :series="[{ label: $t('Sinyal'), color: 'var(--chart-1)', fill: false }, { label: $t('Gürültü'), color: 'var(--chart-2)', fill: false }]">
        <template #legend><span class="small muted">{{ i.ifname }}<template v-if="i.channel"> {{ $t('· kanal') }} {{ i.channel }}</template></span></template>
      </UChart>
    </div>
    <p v-if="!wl.length" class="muted">{{ $t('Kablosuz veriler toplanıyor… (açık kablosuz arabirim yoksa burada grafik çıkmaz)') }}</p>
  </div>
</template>
