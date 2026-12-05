<script setup>
import { ref, computed } from "vue";
import { fmtRate } from "../lib/format";

// Modern dolu-alan gerçek zamanlı grafik: yumuşak eğri + degrade dolgu +
// fare ile crosshair/tooltip. Kütüphanesiz SVG.
const props = defineProps({
  rx: { type: Array, default: () => [] },
  tx: { type: Array, default: () => [] },
  height: { type: Number, default: 220 },
  compact: { type: Boolean, default: false },
});

const uid = Math.random().toString(36).slice(2, 8);
const VW = 600, VH = 200, padT = 8, padB = 6, plotH = VH - padT - padB;
const RX_C = "#185a44", TX_C = "#af946a";

const n = computed(() => Math.max(props.rx.length, props.tx.length, 2));
const peak = computed(() => Math.max(...props.rx, ...props.tx, 1));
const niceMax = computed(() => {
  const p = peak.value, pow = Math.pow(10, Math.floor(Math.log10(p))), f = p / pow;
  const nf = f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10;
  return nf * pow;
});
function xAt(i) { return (i / (n.value - 1)) * VW; }
function yAt(v) { return padT + plotH - (v / niceMax.value) * plotH; }
function pts(arr) { return (arr || []).map((v, i) => ({ x: xAt(i), y: yAt(v) })); }
// Catmull-Rom → kübik bezier (yumuşak eğri)
function smooth(p) {
  if (p.length < 2) return p.length ? `M${p[0].x},${p[0].y}` : "";
  let d = `M${p[0].x.toFixed(1)},${p[0].y.toFixed(1)}`;
  for (let i = 0; i < p.length - 1; i++) {
    const p0 = p[i - 1] || p[i], p1 = p[i], p2 = p[i + 1], p3 = p[i + 2] || p2;
    const c1x = p1.x + (p2.x - p0.x) / 6, c1y = p1.y + (p2.y - p0.y) / 6;
    const c2x = p2.x - (p3.x - p1.x) / 6, c2y = p2.y - (p3.y - p1.y) / 6;
    d += ` C${c1x.toFixed(1)},${c1y.toFixed(1)} ${c2x.toFixed(1)},${c2y.toFixed(1)} ${p2.x.toFixed(1)},${p2.y.toFixed(1)}`;
  }
  return d;
}
const lineRx = computed(() => smooth(pts(props.rx)));
const lineTx = computed(() => smooth(pts(props.tx)));
function areaOf(line, arr) {
  if (!arr || !arr.length) return "";
  const base = padT + plotH;
  return `${line}L${xAt(arr.length - 1).toFixed(1)},${base}L${xAt(0).toFixed(1)},${base}Z`;
}
const areaRx = computed(() => areaOf(lineRx.value, props.rx));
const areaTx = computed(() => areaOf(lineTx.value, props.tx));
const grid = computed(() =>
  [0, 0.25, 0.5, 0.75, 1].map((f) => ({
    f, y: padT + plotH - f * plotH, topPct: ((padT + plotH - f * plotH) / VH) * 100,
    label: fmtRate(niceMax.value * f),
  })),
);
const last = (a) => a[a.length - 1] || 0;
const avg = (a) => (a.length ? a.reduce((s, v) => s + v, 0) / a.length : 0);
const curRx = computed(() => last(props.rx));
const curTx = computed(() => last(props.tx));
const avgRx = computed(() => avg(props.rx));
const avgTx = computed(() => avg(props.tx));
const peakRx = computed(() => Math.max(0, ...props.rx));
const peakTx = computed(() => Math.max(0, ...props.tx));

// hover
const el = ref(null);
const hi = ref(null);
function onMove(e) {
  const r = el.value.getBoundingClientRect();
  const x = Math.min(Math.max(0, e.clientX - r.left), r.width);
  hi.value = Math.round((x / r.width) * (n.value - 1));
}
function onLeave() { hi.value = null; }
const hx = computed(() => (hi.value == null ? 0 : (hi.value / (n.value - 1)) * 100));
const hvRx = computed(() => (hi.value == null ? 0 : props.rx[hi.value] || 0));
const hvTx = computed(() => (hi.value == null ? 0 : props.tx[hi.value] || 0));
const dotRxTop = computed(() => (yAt(hvRx.value) / VH) * 100);
const dotTxTop = computed(() => (yAt(hvTx.value) / VH) * 100);
</script>

<template>
  <div class="w-full">
    <div class="mb-2 flex flex-wrap gap-x-6 gap-y-1 text-[11.5px]">
      <div class="flex items-center gap-1.5">
        <span class="h-2.5 w-2.5 rounded-sm" :style="{ background: RX_C }"></span>
        İndirme <b class="font-mono">{{ fmtRate(curRx) }}</b>
        <span v-if="!compact" class="text-muted">ort {{ fmtRate(avgRx) }} · tepe {{ fmtRate(peakRx) }}</span>
      </div>
      <div class="flex items-center gap-1.5">
        <span class="h-2.5 w-2.5 rounded-sm" :style="{ background: TX_C }"></span>
        Yükleme <b class="font-mono">{{ fmtRate(curTx) }}</b>
        <span v-if="!compact" class="text-muted">ort {{ fmtRate(avgTx) }} · tepe {{ fmtRate(peakTx) }}</span>
      </div>
    </div>

    <div ref="el" class="relative w-full overflow-hidden rounded-lg border border-line bg-[#fbfaf7]"
      :style="{ height: height + 'px' }" @mousemove="onMove" @mouseleave="onLeave">
      <template v-if="!compact">
        <div v-for="g in grid" :key="'l' + g.f"
          class="pointer-events-none absolute left-1 z-10 -translate-y-1/2 rounded bg-[#fbfaf7]/80 px-1 text-[9.5px] text-muted"
          :style="{ top: g.topPct + '%' }">{{ g.label }}</div>
      </template>

      <svg class="absolute inset-0 h-full w-full" :viewBox="`0 0 ${VW} ${VH}`" preserveAspectRatio="none">
        <defs>
          <linearGradient :id="`rx${uid}`" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" :stop-color="RX_C" stop-opacity="0.30" />
            <stop offset="100%" :stop-color="RX_C" stop-opacity="0.02" />
          </linearGradient>
          <linearGradient :id="`tx${uid}`" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" :stop-color="TX_C" stop-opacity="0.28" />
            <stop offset="100%" :stop-color="TX_C" stop-opacity="0.02" />
          </linearGradient>
        </defs>
        <line v-for="g in grid" :key="'g' + g.f" x1="0" :y1="g.y" :x2="VW" :y2="g.y"
          stroke="var(--color-line)" stroke-width="1" vector-effect="non-scaling-stroke" />
        <path :d="areaRx" :fill="`url(#rx${uid})`" />
        <path :d="areaTx" :fill="`url(#tx${uid})`" />
        <path :d="lineTx" fill="none" :stroke="TX_C" stroke-width="2" vector-effect="non-scaling-stroke" stroke-linejoin="round" />
        <path :d="lineRx" fill="none" :stroke="RX_C" stroke-width="2" vector-effect="non-scaling-stroke" stroke-linejoin="round" />
      </svg>

      <!-- crosshair + noktalar + tooltip -->
      <template v-if="hi != null">
        <div class="pointer-events-none absolute top-0 bottom-0 z-20 w-px bg-ink/25" :style="{ left: hx + '%' }"></div>
        <div class="pointer-events-none absolute z-20 h-2 w-2 -translate-x-1/2 -translate-y-1/2 rounded-full border border-white" :style="{ left: hx + '%', top: dotRxTop + '%', background: RX_C }"></div>
        <div class="pointer-events-none absolute z-20 h-2 w-2 -translate-x-1/2 -translate-y-1/2 rounded-full border border-white" :style="{ left: hx + '%', top: dotTxTop + '%', background: TX_C }"></div>
        <div class="pointer-events-none absolute top-1.5 z-30 -translate-x-1/2 rounded-md border border-line bg-white/95 px-2 py-1 text-[10.5px] shadow-sm"
          :style="{ left: Math.min(Math.max(hx, 12), 88) + '%' }">
          <div class="flex items-center gap-1.5"><span class="h-2 w-2 rounded-sm" :style="{background:RX_C}"></span>{{ fmtRate(hvRx) }}</div>
          <div class="flex items-center gap-1.5"><span class="h-2 w-2 rounded-sm" :style="{background:TX_C}"></span>{{ fmtRate(hvTx) }}</div>
        </div>
      </template>
    </div>
  </div>
</template>
