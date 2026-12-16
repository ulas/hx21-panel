<script setup>
import { t as $t } from '../lib/i18n';
// uPlot tabanlı zaman serisi grafiği: birimli eksenler, üzerine gelince ipucu, süre seçimi.
import { onMounted, onUnmounted, ref, watch, computed } from 'vue';
import uPlot from 'uplot';
import 'uplot/dist/uPlot.min.css';
import { chart } from '../lib/chartstate';
import { ui } from '../lib/ui';

const props = defineProps({
  series: Array,          // [{ label, color, fill? }]
  data: Function,         // () => [zamanlar(sn), seri1, seri2, ...]  (seriler grafik birimiyle)
  unit: { type: String, default: 'count' }, // bps | pct | load | dbm | count
  height: { type: Number, default: 220 },
  tick: Number,           // değişince veri yenilenir
  title: String,
  ranges: { type: Boolean, default: true },
});

const box = ref(null), tip = ref(null);
let u = null, ro = null;

const RANGES = [[60, $t('1 dk')], [300, $t('5 dk')], [900, $t('15 dk')], [3600, $t('1 sa')]];

function fmt(v, short) {
  if (v == null || isNaN(v)) return '—';
  switch (props.unit) {
    case 'bps': {
      const a = Math.abs(v);
      const [d, s] = a >= 1e9 ? [1e9, 'Gbit/s'] : a >= 1e6 ? [1e6, 'Mbit/s'] : a >= 1e3 ? [1e3, 'kbit/s'] : [1, 'bit/s'];
      const n = v / d;
      return `${n.toLocaleString('tr-TR', { maximumFractionDigits: n < 10 ? (short ? 1 : 2) : n < 100 ? 1 : 0 })} ${s}`;
    }
    case 'pct': return `%${v.toLocaleString('tr-TR', { maximumFractionDigits: short ? 0 : 1 })}`;
    case 'load': return v.toLocaleString('tr-TR', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
    case 'dbm': return `${Math.round(v)} dBm`;
    default: return Math.round(v).toLocaleString('tr-TR');
  }
}
const hhmmss = (t) => new Date(t * 1000).toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
const hhmm = (t) => new Date(t * 1000).toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' });

const cur = ref([]);   // son değerler (gösterge)
function lastVals(d) {
  cur.value = props.series.map((_, i) => { const a = d[i + 1] || []; for (let k = a.length - 1; k >= 0; k--) if (a[k] != null) return a[k]; return null; });
}

function tooltipPlugin() {
  return {
    hooks: {
      setCursor: (u) => {
        const el = tip.value;
        const i = u.cursor.idx;
        if (i == null || u.cursor.left < 0) { el.style.display = 'none'; return; }
        let html = `<div class="ut-t">${hhmmss(u.data[0][i])}</div>`;
        props.series.forEach((s, k) => {
          if (!u.series[k + 1].show) return;
          html += `<div class="ut-r"><i style="background:${col(s.color)}"></i><span>${s.label}</span><b>${fmt(u.data[k + 1][i])}</b></div>`;
        });
        el.innerHTML = html;
        el.style.display = 'block';
        const W = u.over.clientWidth, w = el.offsetWidth;
        let x = u.cursor.left + 14;
        if (x + w > W) x = u.cursor.left - w - 14;
        el.style.transform = `translate(${Math.max(0, x)}px, ${Math.max(0, u.cursor.top - 20)}px)`;
      },
    },
  };
}

// tema değişkenlerini kanvas için çöz ('var(--chart-1)' → '#4665DE')
function col(c) {
  const m = /^var\((--[\w-]+)\)$/.exec(c || '');
  return m ? getComputedStyle(document.documentElement).getPropertyValue(m[1]).trim() : c;
}
// yumuşak çizgi: monoton kübik eğri (tepe/dip taşması yapmaz, 0'ın altına inmez)
const SMOOTH = uPlot.paths.spline ? uPlot.paths.spline() : undefined;

function opts(width) {
  const axisFont = '12px ' + getComputedStyle(document.body).fontFamily;   // temanın yazı tipi (Montserrat / Outfit)
  const AX = col('var(--axis)'), GR = col('var(--grid)');
  const yRange = props.unit === 'pct' ? [0, 100] : null;
  return {
    width, height: props.height,
    padding: [10, 8, 0, 0],
    legend: { show: false },
    cursor: { drag: { x: false, y: false }, points: { size: 7, width: 2 }, y: false },
    plugins: [tooltipPlugin()],
    scales: {
      x: { time: true, range: (u, min, max) => { const now = Math.floor(Date.now() / 1000); const lo = Math.max(now - chart.range, (u.data[0][0] ?? now - chart.range)); return [Math.min(lo, now - 10), Math.max(max ?? now, now)]; } },
      y: { range: yRange ? () => yRange : (u, min, max) => {
        if (props.unit === 'dbm') return [Math.floor(((min ?? -90) - 5) / 10) * 10, Math.ceil(((max ?? -30) + 5) / 10) * 10];
        const floor = { bps: 1000, load: 1, count: 10 }[props.unit] ?? 1;
        const hi = Math.max(floor, (max ?? 0) * 1.15);
        return [0, hi];
      } },
    },
    axes: [
      { stroke: AX, font: axisFont, grid: { stroke: GR, width: 1 }, ticks: { stroke: GR, width: 1, size: 4 },
        values: (u, vals) => { const sec = vals.length > 1 && vals[1] - vals[0] < 60; return vals.map((v) => (sec ? hhmmss(v) : hhmm(v))); }, space: 90 },
      { stroke: AX, font: axisFont, grid: { stroke: GR, width: 1 }, ticks: { show: false }, size: 76,
        values: (u, vals) => vals.map((v) => fmt(v, true)), space: 36 },
    ],
    series: [
      {},
      ...props.series.map((s) => { const c = col(s.color); return { label: s.label, stroke: c, width: 2, spanGaps: false, paths: SMOOTH,
        fill: s.fill === false ? undefined : c + '26', points: { show: false } }; }),
    ],
  };
}

function refresh() {
  if (!u) return;
  const d = props.data();
  u.setData(d, false);
  u.setScale('x', { min: null, max: null });
  u.redraw(true, true);
  lastVals(d);
}

onMounted(() => {
  const d = props.data();
  u = new uPlot(opts(box.value.clientWidth || 600), d, box.value);
  u.over.appendChild(tip.value);
  lastVals(d);
  ro = new ResizeObserver(() => { if (u && box.value.clientWidth) u.setSize({ width: box.value.clientWidth, height: props.height }); });
  ro.observe(box.value);
});
onUnmounted(() => { ro?.disconnect(); u?.destroy(); u = null; });
watch(() => props.tick, refresh);
watch(() => ui.applied, () => { if (!u) return; const w = box.value.clientWidth; u.destroy(); u = new uPlot(opts(w || 600), props.data(), box.value); u.over.appendChild(tip.value); });
watch(() => chart.range, () => { if (u) { u.setScale('x', { min: null, max: null }); u.redraw(true, true); } });
const hasData = computed(() => props.tick >= 0);
</script>

<template>
  <div class="uchart">
    <div class="uchart-h">
      <h2 v-if="title">{{ title }}</h2>
      <slot name="head" />
      <div v-if="ranges" class="seg seg-sm right" role="group" :aria-label="$t('Süre')">
        <button v-for="r in RANGES" :key="r[0]" :class="{ on: chart.range === r[0] }" :aria-pressed="chart.range === r[0]" @click="chart.range = r[0]">{{ r[1] }}</button>
      </div>
    </div>
    <div ref="box" class="uchart-c" :style="{ height: height + 'px' }" v-show="hasData" />
    <div ref="tip" class="utip" style="display:none" />
    <div class="legend">
      <span v-for="(s, i) in series" :key="s.label"><i :style="{ background: s.color }" />{{ s.label }}: <b>{{ fmt(cur[i]) }}</b></span>
      <slot name="legend" />
    </div>
  </div>
</template>

<style>
.uchart-h { display: flex; align-items: center; gap: 10px; margin-bottom: 8px; flex-wrap: wrap; }
.uchart-h h2 { margin: 0; }
.uchart-c { position: relative; width: 100%; }
.seg-sm button { padding: 4px 10px; font-size: 12.5px; }
/* ApexCharts benzeri açık ipucu */
/* ApexCharts benzeri ipucu (tema değişkenleriyle) */
.utip { position: absolute; top: 0; left: 0; z-index: 10; pointer-events: none; min-width: 180px; overflow: hidden;
  background: var(--tip-bg); color: var(--tip-fg); border: 1px solid var(--tip-bd); border-radius: 6px; box-shadow: 2px 2px 8px rgb(0 0 0 / .14);
  font-size: 12.5px; line-height: 1.45; }
.utip .ut-t { padding: 6px 10px; background: var(--tip-head); border-bottom: 1px solid var(--tip-head-bd); font-weight: 650; }
.utip .ut-r { display: flex; align-items: center; gap: 8px; padding: 4px 10px; }
.utip .ut-r:last-child { padding-bottom: 7px; }
.utip .ut-r:nth-child(2) { padding-top: 7px; }
.utip .ut-r i { width: 11px; height: 11px; border-radius: 50%; flex: none; }
.utip .ut-r span { flex: 1; color: var(--tip-key); }
.utip .ut-r b { font-weight: 650; }
.uplot { font-family: inherit; }
</style>
