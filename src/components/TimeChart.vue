<script setup>
import { ref, computed } from "vue";

// Genel çok-serili modern alan grafiği: yumuşak eğri + degrade + hover tooltip.
const props = defineProps({
  series: { type: Array, default: () => [] }, // [{name, data:[], color?}]
  height: { type: Number, default: 240 },
  format: { type: Function, default: (v) => String(Math.round(v)) },
});

const uid = Math.random().toString(36).slice(2, 8);
const PALETTE = ["#185a44", "#af946a", "#6d9886", "#8dbaa7", "#9a5a45", "#c79a4a"];
const VW = 600, VH = 200, padT = 8, padB = 6, plotH = VH - padT - padB;

const colored = computed(() => props.series.map((s, i) => ({ ...s, color: s.color || PALETTE[i % PALETTE.length] })));
const n = computed(() => Math.max(2, ...props.series.map((s) => (s.data || []).length)));
const peak = computed(() => { let m = 1; for (const s of props.series) for (const v of s.data || []) if (v > m) m = v; return m; });
const niceMax = computed(() => { const p = peak.value, pow = Math.pow(10, Math.floor(Math.log10(p))), f = p / pow; return (f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10) * pow; });
function xAt(i) { return (i / (n.value - 1)) * VW; }
function yAt(v) { return padT + plotH - (v / niceMax.value) * plotH; }
function smooth(d) {
  const p = (d || []).map((v, i) => ({ x: xAt(i), y: yAt(v) }));
  if (p.length < 2) return p.length ? `M${p[0].x},${p[0].y}` : "";
  let s = `M${p[0].x.toFixed(1)},${p[0].y.toFixed(1)}`;
  for (let i = 0; i < p.length - 1; i++) {
    const a = p[i - 1] || p[i], b = p[i], c = p[i + 1], e = p[i + 2] || c;
    s += ` C${(b.x + (c.x - a.x) / 6).toFixed(1)},${(b.y + (c.y - a.y) / 6).toFixed(1)} ${(c.x - (e.x - b.x) / 6).toFixed(1)},${(c.y - (e.y - b.y) / 6).toFixed(1)} ${c.x.toFixed(1)},${c.y.toFixed(1)}`;
  }
  return s;
}
function area(d) { if (!d || !d.length) return ""; const base = padT + plotH; return `${smooth(d)}L${xAt(d.length - 1).toFixed(1)},${base}L${xAt(0).toFixed(1)},${base}Z`; }
const grid = computed(() => [0, 0.25, 0.5, 0.75, 1].map((f) => ({ f, y: padT + plotH - f * plotH, topPct: ((padT + plotH - f * plotH) / VH) * 100, label: props.format(niceMax.value * f) })));
const lastOf = (d) => (d && d.length ? d[d.length - 1] : 0);

const el = ref(null);
const hi = ref(null);
function onMove(e) { const r = el.value.getBoundingClientRect(); const x = Math.min(Math.max(0, e.clientX - r.left), r.width); hi.value = Math.round((x / r.width) * (n.value - 1)); }
function onLeave() { hi.value = null; }
const hx = computed(() => (hi.value == null ? 0 : (hi.value / (n.value - 1)) * 100));
function topFor(d) { return (yAt((d || [])[hi.value] || 0) / VH) * 100; }
</script>

<template>
  <div class="w-full">
    <div class="mb-2 flex flex-wrap gap-x-5 gap-y-1 text-[11.5px]">
      <div v-for="s in colored" :key="s.name" class="flex items-center gap-1.5">
        <span class="h-2.5 w-2.5 rounded-sm" :style="{ background: s.color }"></span>
        {{ s.name }} <b class="font-mono">{{ format(lastOf(s.data)) }}</b>
      </div>
    </div>
    <div ref="el" class="relative w-full overflow-hidden rounded-lg border border-line bg-[#fbfaf7]"
      :style="{ height: height + 'px' }" @mousemove="onMove" @mouseleave="onLeave">
      <div v-for="g in grid" :key="'l' + g.f"
        class="pointer-events-none absolute left-1 z-10 -translate-y-1/2 rounded bg-[#fbfaf7]/80 px-1 text-[9.5px] text-muted"
        :style="{ top: g.topPct + '%' }">{{ g.label }}</div>
      <svg class="absolute inset-0 h-full w-full" :viewBox="`0 0 ${VW} ${VH}`" preserveAspectRatio="none">
        <defs>
          <linearGradient v-for="(s, i) in colored" :key="'grad' + i" :id="`g${uid}${i}`" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" :stop-color="s.color" stop-opacity="0.28" />
            <stop offset="100%" :stop-color="s.color" stop-opacity="0.02" />
          </linearGradient>
        </defs>
        <line v-for="g in grid" :key="'g' + g.f" x1="0" :y1="g.y" :x2="VW" :y2="g.y"
          stroke="var(--color-line)" stroke-width="1" vector-effect="non-scaling-stroke" />
        <template v-for="(s, i) in colored" :key="s.name">
          <path :d="area(s.data)" :fill="`url(#g${uid}${i})`" />
          <path :d="smooth(s.data)" fill="none" :stroke="s.color" stroke-width="2" vector-effect="non-scaling-stroke" stroke-linejoin="round" />
        </template>
      </svg>
      <template v-if="hi != null">
        <div class="pointer-events-none absolute top-0 bottom-0 z-20 w-px bg-ink/25" :style="{ left: hx + '%' }"></div>
        <div v-for="(s, i) in colored" :key="'d' + i" class="pointer-events-none absolute z-20 h-2 w-2 -translate-x-1/2 -translate-y-1/2 rounded-full border border-white"
          :style="{ left: hx + '%', top: topFor(s.data) + '%', background: s.color }"></div>
        <div class="pointer-events-none absolute top-1.5 z-30 -translate-x-1/2 rounded-md border border-line bg-white/95 px-2 py-1 text-[10.5px] shadow-sm"
          :style="{ left: Math.min(Math.max(hx, 12), 88) + '%' }">
          <div v-for="(s, i) in colored" :key="'t' + i" class="flex items-center gap-1.5">
            <span class="h-2 w-2 rounded-sm" :style="{ background: s.color }"></span>{{ format((s.data || [])[hi] || 0) }}
          </div>
        </div>
      </template>
    </div>
  </div>
</template>
