<script setup>
import { computed } from "vue";
import { fmtRate } from "../lib/format";

// İki serili (indirme/yükleme) dolu-alan gerçek zamanlı grafik.
// Kütüphanesiz: sabit 600x200 koordinat uzayında SVG, kaba piksel
// boyutundan bağımsız; preserveAspectRatio=none ile konteyneri doldurur,
// çizgi kalınlığı vector-effect ile sabit kalır.
const props = defineProps({
  rx: { type: Array, default: () => [] }, // bayt/sn örnekleri
  tx: { type: Array, default: () => [] },
  height: { type: Number, default: 220 },
  compact: { type: Boolean, default: false },
});

const VW = 600;
const VH = 200;
const padT = 6;
const padB = 6;
const plotH = VH - padT - padB;

const n = computed(() => Math.max(props.rx.length, props.tx.length, 2));
const peak = computed(() => Math.max(...props.rx, ...props.tx, 1));
// "güzel" üst sınır (1/2/5 × 10^k)
const niceMax = computed(() => {
  const p = peak.value;
  const pow = Math.pow(10, Math.floor(Math.log10(p)));
  const f = p / pow;
  const nf = f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10;
  return nf * pow;
});

function xAt(i) {
  return (i / (n.value - 1)) * VW;
}
function yAt(v) {
  return padT + plotH - (v / niceMax.value) * plotH;
}
function toLine(arr) {
  if (!arr.length) return "";
  return arr.map((v, i) => `${i ? "L" : "M"}${xAt(i).toFixed(1)},${yAt(v).toFixed(1)}`).join(" ");
}
function toArea(arr) {
  if (!arr.length) return "";
  const base = padT + plotH;
  return `${toLine(arr)}L${xAt(arr.length - 1).toFixed(1)},${base}L${xAt(0).toFixed(1)},${base}Z`;
}

const lineRx = computed(() => toLine(props.rx));
const lineTx = computed(() => toLine(props.tx));
const areaRx = computed(() => toArea(props.rx));
const areaTx = computed(() => toArea(props.tx));

const grid = computed(() =>
  [0, 0.25, 0.5, 0.75, 1].map((f) => ({
    f,
    y: padT + plotH - f * plotH,
    topPct: ((padT + plotH - f * plotH) / VH) * 100,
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
</script>

<template>
  <div class="w-full">
    <div class="mb-2 flex flex-wrap gap-x-6 gap-y-1 text-[11.5px]">
      <div class="flex items-center gap-1.5">
        <span class="h-2.5 w-2.5 rounded-sm" style="background:#185a44"></span>
        İndirme <b class="font-mono">{{ fmtRate(curRx) }}</b>
        <span v-if="!compact" class="text-muted">ort {{ fmtRate(avgRx) }} · tepe {{ fmtRate(peakRx) }}</span>
      </div>
      <div class="flex items-center gap-1.5">
        <span class="h-2.5 w-2.5 rounded-sm" style="background:#af946a"></span>
        Yükleme <b class="font-mono">{{ fmtRate(curTx) }}</b>
        <span v-if="!compact" class="text-muted">ort {{ fmtRate(avgTx) }} · tepe {{ fmtRate(peakTx) }}</span>
      </div>
    </div>

    <div class="relative w-full overflow-hidden rounded-lg border border-line bg-[#fbfaf7]" :style="{ height: height + 'px' }">
      <!-- y ekseni etiketleri (üstteki hariç) -->
      <template v-if="!compact">
        <div
          v-for="g in grid"
          :key="'l' + g.f"
          class="pointer-events-none absolute left-1 z-10 -translate-y-1/2 rounded bg-[#fbfaf7]/80 px-1 text-[9.5px] text-muted"
          :style="{ top: g.topPct + '%' }"
        >{{ g.label }}</div>
      </template>

      <svg class="absolute inset-0 h-full w-full" :viewBox="`0 0 ${VW} ${VH}`" preserveAspectRatio="none">
        <line
          v-for="g in grid"
          :key="'g' + g.f"
          x1="0" :y1="g.y" :x2="VW" :y2="g.y"
          stroke="var(--color-line)" stroke-width="1" vector-effect="non-scaling-stroke"
        />
        <path :d="areaRx" fill="#185a44" opacity="0.16" />
        <path :d="areaTx" fill="#af946a" opacity="0.16" />
        <path :d="lineRx" fill="none" stroke="#185a44" stroke-width="1.8" vector-effect="non-scaling-stroke" />
        <path :d="lineTx" fill="none" stroke="#af946a" stroke-width="1.8" vector-effect="non-scaling-stroke" />
      </svg>
    </div>
  </div>
</template>
