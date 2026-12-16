<script setup>
// Hafif SVG çizgi grafik (h173dash/luci-theme-hx21 tarzı, kütüphanesiz)
import { computed } from 'vue';
const props = defineProps({
  series: Array, // [{ data:[num], color, label }]
  height: { type: Number, default: 160 },
  points: { type: Number, default: 60 },
  fmt: { type: Function, default: (v) => v },
});
const W = 600;
const max = computed(() => Math.max(1, ...props.series.flatMap((s) => s.data)));
function path(data) {
  const n = props.points, h = props.height - 8;
  const off = n - data.length;
  return data.map((v, i) => `${i ? 'L' : 'M'}${(((off + i) / (n - 1)) * W).toFixed(1)},${(4 + h - (v / max.value) * h).toFixed(1)}`).join('');
}
const grid = computed(() => [0.25, 0.5, 0.75].map((f) => 4 + (props.height - 8) * f));
</script>
<template>
  <div>
    <svg class="chart" :viewBox="`0 0 ${W} ${height}`" preserveAspectRatio="none" :style="{ height: height + 'px' }">
      <line v-for="y in grid" :key="y" x1="0" :y1="y" :x2="W" :y2="y" stroke="var(--grid)" stroke-width="1" vector-effect="non-scaling-stroke" />
      <path v-for="s in series" :key="s.label" :d="path(s.data)" fill="none" :stroke="s.color" stroke-width="2"
        stroke-linejoin="round" stroke-linecap="round" vector-effect="non-scaling-stroke" />
    </svg>
    <div class="legend row" style="margin-top:6px">
      <span v-for="s in series" :key="s.label"><i :style="{ background: s.color }" />{{ s.label }}: <b style="color:var(--ink)">{{ fmt(s.data[s.data.length - 1] ?? 0) }}</b></span>
      <span class="right">tepe {{ fmt(max) }}</span>
    </div>
  </div>
</template>
