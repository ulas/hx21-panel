<script setup>
import { ref, computed, onMounted, watch } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import TimeChart from "../../components/TimeChart.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { checkInstalled, pkgManager } from "../../lib/pkg";
import { listRrd, rrdExport, RANGES } from "../../lib/rrd";
import { exec, readFile, writeFile } from "../../lib/exec";
import { RefreshCw, Save, Download } from "lucide-vue-next";

const COLLECTD_CONF = `BaseDir "/var/run/collectd"
Interval 30
LoadPlugin cpu
LoadPlugin load
LoadPlugin memory
LoadPlugin interface
LoadPlugin uptime
LoadPlugin rrdtool
<Plugin rrdtool>
\tDataDir "/tmp/rrd"
\tRRASingle true
\tRRATimespan 3600
\tRRATimespan 86400
\tRRATimespan 604800
\tRRATimespan 2678400
</Plugin>
`;

const installed = ref(null);
const hasRrdtool = ref(true);
const catalog = ref([]);      // [{id,title,fmt,series,rename}]
const graphId = ref("");
const range = ref(86400);
const chartSeries = ref([]);
const loading = ref(false);
const msg = ref("");
const cfg = ref("");
const showCfg = ref(false);
const setupBusy = ref(false);

function humanize(v) {
  const a = Math.abs(v);
  if (a >= 1e9) return (v / 1e9).toFixed(1) + "G";
  if (a >= 1e6) return (v / 1e6).toFixed(1) + "M";
  if (a >= 1e3) return (v / 1e3).toFixed(1) + "k";
  if (a >= 1) return v.toFixed(a < 10 ? 1 : 0);
  return v.toFixed(2);
}
const FMT = {
  rate: (v) => humanize(v) + "/s",
  bytes: (v) => humanize(v) + "B",
  num: (v) => humanize(v),
};
const curGraph = computed(() => catalog.value.find((g) => g.id === graphId.value) || null);
const graphOptions = computed(() => catalog.value.map((g) => ({ value: g.id, label: g.title })));
const fmtFn = computed(() => FMT[curGraph.value ? curGraph.value.fmt : "num"] || FMT.num);
const ready = computed(() => installed.value && hasRrdtool.value && catalog.value.length);

// RRD dosyalarını LuCI mantığıyla anlamlı grafiklere grupla
function buildCatalog(groups) {
  const cat = [];
  const order = Object.keys(groups).sort();
  // interface, memory, load önce; cpu sonra
  const prio = (p) => p.startsWith("interface-") ? 0 : p === "memory" ? 1 : p === "load" ? 2 : p.startsWith("cpu-") ? 3 : 4;
  order.sort((a, b) => prio(a) - prio(b) || a.localeCompare(b));
  for (const plugin of order) {
    const files = groups[plugin];
    if (plugin.startsWith("interface-")) {
      const name = plugin.slice("interface-".length);
      const oct = files.find((f) => f.type === "if_octets");
      if (oct) cat.push({ id: plugin + ":oct", title: `Arayüz ${name} · Trafik`, fmt: "rate", rename: { rx: "İndirme", tx: "Yükleme" }, series: [{ file: oct.file }] });
      const pkt = files.find((f) => f.type === "if_packets");
      if (pkt) cat.push({ id: plugin + ":pkt", title: `Arayüz ${name} · Paket/s`, fmt: "num", rename: { rx: "Gelen", tx: "Giden" }, series: [{ file: pkt.file }] });
    } else if (plugin === "memory") {
      cat.push({ id: "memory", title: "Bellek", fmt: "bytes", series: files.map((f) => ({ file: f.file, label: f.type.replace("memory-", "") })) });
    } else if (plugin === "load") {
      if (files[0]) cat.push({ id: "load", title: "Sistem Yükü (1/5/15)", fmt: "num", series: [{ file: files[0].file }] });
    } else if (plugin.startsWith("cpu-")) {
      cat.push({ id: plugin, title: `CPU ${plugin.slice(4)}`, fmt: "num", series: files.filter((f) => !/idle/.test(f.type)).map((f) => ({ file: f.file, label: f.type.replace("cpu-", "") })) });
    } else if (plugin === "uptime") {
      /* grafik değil, atla */
    } else {
      for (const f of files) cat.push({ id: plugin + ":" + f.type, title: `${plugin} · ${f.type}`, fmt: "num", series: [{ file: f.file }] });
    }
  }
  return cat;
}

async function detect() {
  installed.value = await checkInstalled({ config: "collectd", bin: "collectd" });
  if (installed.value) {
    const r = await exec("sh", ["-c", "[ -x /usr/bin/rrdtool ] || command -v rrdtool >/dev/null; echo $?"]);
    hasRrdtool.value = (r.stdout || "").trim().startsWith("0");
    await loadCatalog();
    try { cfg.value = await readFile("/etc/collectd.conf"); } catch { cfg.value = COLLECTD_CONF; }
  }
}
async function loadCatalog() {
  const groups = await listRrd();
  catalog.value = buildCatalog(groups);
  if (catalog.value.length) {
    if (!graphId.value || !catalog.value.find((g) => g.id === graphId.value)) graphId.value = catalog.value[0].id;
    draw();
  }
}
async function draw() {
  const g = curGraph.value;
  if (!g) return;
  loading.value = true;
  try {
    const out = [];
    for (const s of g.series) {
      const d = await rrdExport(s.file, s.ds ? [s.ds] : null, range.value);
      if (d.series.length <= 1) {
        const ser = d.series[0];
        if (ser) out.push({ name: s.label || ser.name, data: ser.data });
      } else {
        for (const ser of d.series) out.push({ name: (g.rename && g.rename[ser.name]) || ser.name, data: ser.data });
      }
    }
    chartSeries.value = out;
    msg.value = out.length ? "" : "Veri yok.";
  } catch (e) { msg.value = "Hata: " + e.message; }
  loading.value = false;
}
async function saveCfg() {
  try { await writeFile("/etc/collectd.conf", cfg.value); await exec("sh", ["-c", "/etc/init.d/collectd restart"]).catch(() => {}); msg.value = "Kaydedildi ve yeniden başlatıldı."; }
  catch (e) { msg.value = "Hata: " + e.message; }
}
async function setup() {
  setupBusy.value = true; msg.value = "Paketler kuruluyor…";
  try {
    const pm = await pkgManager();
    const pkgs = "collectd collectd-mod-rrdtool collectd-mod-cpu collectd-mod-interface collectd-mod-memory collectd-mod-load collectd-mod-uptime rrdtool1";
    await exec("sh", ["-c", (pm === "apk" ? "apk update && apk add " : "opkg update && opkg install ") + pkgs]);
    await exec("sh", ["-c", "mkdir -p /tmp/rrd"]);
    await writeFile("/etc/collectd.conf", COLLECTD_CONF);
    await exec("sh", ["-c", "/etc/init.d/collectd enable; /etc/init.d/collectd restart"]);
    msg.value = "Kuruldu ve başlatıldı. ~1 dakika sonra 'Yenile'ye basın.";
    await detect();
  } catch (e) { msg.value = "Kurulum hatası: " + e.message; }
  setupBusy.value = false;
}
watch([graphId, range], draw);
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="collectd-mod-rrdtool" title="İstatistikler (collectd + RRD)" @installed="detect" />
    <template v-else-if="installed">
      <div v-if="!hasRrdtool || !catalog.length" class="mb-4 rounded-xl border border-line bg-white p-5">
        <h3 class="text-[15px] font-semibold">İstatistik toplama hazır değil</h3>
        <p class="mt-1 text-[13px] text-muted">
          <template v-if="!hasRrdtool"><b>rrdtool</b> ve RRD eklentisi eksik. </template>
          <template v-else>Henüz <b>/tmp/rrd</b> altında grafik verisi yok. </template>
          Aşağıdaki düğme gerekli paketleri kurar, çalışan bir <code class="font-mono">collectd.conf</code> yazar ve servisi başlatır.
        </p>
        <button @click="setup" :disabled="setupBusy" class="mt-3 flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
          <Download class="h-4 w-4" /> {{ setupBusy ? "Kuruluyor…" : "Kur ve Başlat" }}
        </button>
        <p v-if="msg" class="mt-3 text-[12.5px] text-sage">{{ msg }}</p>
      </div>

      <Panel title="İstatistik Grafiği" icon-name="TrendingUp">
        <template #actions>
          <div class="flex items-center gap-2">
            <div class="w-56"><SelectInput v-model="graphId" :options="graphOptions" /></div>
            <div class="w-36"><SelectInput v-model="range" :options="RANGES.map(r=>({value:r.value,label:r.label}))" /></div>
            <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="loadCatalog">
              <RefreshCw class="h-3.5 w-3.5" :class="loading ? 'animate-spin' : ''" /> Yenile
            </button>
          </div>
        </template>
        <TimeChart v-if="ready && chartSeries.length" :series="chartSeries" :format="fmtFn" :height="280" />
        <p v-else class="py-10 text-center text-[13px] text-muted">
          {{ catalog.length ? (msg || "Grafik seçin.") : "Veri bekleniyor — yukarıdan kurulumu tamamlayın." }}
        </p>
      </Panel>

      <Panel title="collectd Yapılandırması" icon-name="Settings">
        <template #actions>
          <div class="flex gap-1.5">
            <button @click="showCfg = !showCfg" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off">{{ showCfg ? "Gizle" : "Düzenle" }}</button>
            <button v-if="showCfg" @click="saveCfg" class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95"><Save class="h-3.5 w-3.5" /> Kaydet</button>
          </div>
        </template>
        <textarea v-if="showCfg" v-model="cfg" rows="16" spellcheck="false" class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12px] leading-relaxed outline-none focus:border-sage"></textarea>
        <p v-else class="text-[12.5px] text-muted">collectd eklentileri <code class="font-mono">/etc/collectd.conf</code> üzerinden yönetilir; her eklenti <code class="font-mono">/tmp/rrd</code> altında RRD üretir ve burada anlamlı grafiklere gruplanır.</p>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
