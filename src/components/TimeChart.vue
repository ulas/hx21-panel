<script setup>
import { computed } from "vue";

// Genel çok-serili dolu-alan zaman grafiği (kütüphanesiz SVG).
const props = defineProps({
  series: { type: Array, default: () => [] }, // [{name, data:[], color?}]
  height: { type: Number, default: 240 },
  format: { type: Function, default: (v) => String(Math.round(v)) },
});

const PALETTE = ["#185a44", "#af946a", "#6d9886", "#8dbaa7", "#9a5a45", "#c79a4a"];
const VW = 600, VH = 200, padT = 6, padB = 6, plotH = VH - padT - padB;

const colored = computed(() =>
  props.series.map((s, i) => ({ ...s, color: s.color || PALETTE[i % PALETTE.length] })),
);
const n = computed(() => Math.max(2, ...props.series.map((s) => (s.data || []).length)));
const peak = computed(() => {
  let m = 1;
  for (const s of props.series) for (const v of s.data || []) if (v > m) m = v;
  return m;
});
const niceMax = computed(() => {
  const p = peak.value, pow = Math.pow(10, Math.floor(Math.log10(p))), f = p / pow;
  const nf = f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10;
  return nf * pow;
});
function xAt(i) { return (i / (n.value - 1)) * VW; }
function yAt(v) { return padT + plotH - (v / niceMax.value) * plotH; }
function line(d) { return (d || []).map((v, i) => `${i ? "L" : "M"}${xAt(i).toFixed(1)},${yAt(v).toFixed(1)}`).join(" "); }
function area(d) {
  if (!d || !d.length) return "";
  const base = padT + plotH;
  return `${line(d)}L${xAt(d.length - 1).toFixed(1)},${base}L${xAt(0).toFixed(1)},${base}Z`;
}
const grid = computed(() =>
  [0, 0.25, 0.5, 0.75, 1].map((f) => ({
    f, y: padT + plotH - f * plotH, topPct: ((padT + plotH - f * plotH) / VH) * 100,
    label: props.format(niceMax.value * f),
  })),
);
const lastOf = (d) => (d && d.length ? d[d.length - 1] : 0);
</script>

<template>
  <div class="w-full">
    <div class="mb-2 flex flex-wrap gap-x-5 gap-y-1 text-[11.5px]">
      <div v-for="s in colored" :key="s.name" class="flex items-center gap-1.5">
        <span class="h-2.5 w-2.5 rounded-sm" :style="{ background: s.color }"></span>
        {{ s.name }} <b class="font-mono">{{ format(lastOf(s.data)) }}</b>
      </div>
    </div>
    <div class="relative w-full overflow-hidden rounded-lg border border-line bg-[#fbfaf7]" :style="{ height: height + 'px' }">
      <div v-for="g in grid" :key="'l' + g.f"
        class="pointer-events-none absolute left-1 z-10 -translate-y-1/2 rounded bg-[#fbfaf7]/80 px-1 text-[9.5px] text-muted"
        :style="{ top: g.topPct + '%' }">{{ g.label }}</div>
      <svg class="absolute inset-0 h-full w-full" :viewBox="`0 0 ${VW} ${VH}`" preserveAspectRatio="none">
        <line v-for="g in grid" :key="'g' + g.f" x1="0" :y1="g.y" :x2="VW" :y2="g.y"
          stroke="var(--color-line)" stroke-width="1" vector-effect="non-scaling-stroke" />
        <template v-for="s in colored" :key="s.name">
          <path :d="area(s.data)" :fill="s.color" opacity="0.13" />
          <path :d="line(s.data)" fill="none" :stroke="s.color" stroke-width="1.6" vector-effect="non-scaling-stroke" />
        </template>
      </svg>
    </div>
  </div>
</template>
