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

const installed = ref(null);      // collectd kurulu mu
const hasRrdtool = ref(true);
const groups = ref({});
const fileOptions = ref([]);
const file = ref("");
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
  if (a >= 1) return v.toFixed(0);
  return v.toFixed(2);
}
const fmt = computed(() => { const rate = /octets|bitrate|if_/.test(file.value); return (v) => humanize(v) + (rate ? "/s" : ""); });
const ready = computed(() => installed.value && hasRrdtool.value && fileOptions.value.length);

async function detect() {
  installed.value = await checkInstalled({ config: "collectd", bin: "collectd" });
  if (installed.value) {
    // rrdtool: mutlak yol + PATH
    const r = await exec("sh", ["-c", "[ -x /usr/bin/rrdtool ] || command -v rrdtool >/dev/null; echo $?"]);
    hasRrdtool.value = (r.stdout || "").trim().startsWith("0");
    await loadFiles();
    try { cfg.value = await readFile("/etc/collectd.conf"); } catch { cfg.value = COLLECTD_CONF; }
  }
}
async function loadFiles() {
  groups.value = await listRrd();
  const opts = [];
  for (const [plugin, arr] of Object.entries(groups.value))
    for (const it of arr) opts.push({ value: it.file, label: `${plugin} · ${it.type}` });
  fileOptions.value = opts;
  if (opts.length && !file.value) file.value = opts[0].value;
  else if (file.value) draw();
}
async function draw() {
  if (!file.value) return;
  loading.value = true;
  try {
    const d = await rrdExport(file.value, null, range.value);
    chartSeries.value = d.series;
    msg.value = d.series.length ? "" : "Bu metrik için veri yok.";
  } catch (e) { msg.value = "Hata: " + e.message; }
  loading.value = false;
}
async function saveCfg() {
  try { await writeFile("/etc/collectd.conf", cfg.value); await exec("sh", ["-c", "/etc/init.d/collectd restart"]).catch(() => {}); msg.value = "collectd.conf kaydedildi ve yeniden başlatıldı."; }
  catch (e) { msg.value = "Hata: " + e.message; }
}

// Tek tıkla: gerekli paketleri kur + collectd.conf yaz + başlat
async function setup() {
  setupBusy.value = true; msg.value = "Paketler kuruluyor… (birkaç dakika sürebilir)";
  try {
    const pm = await pkgManager();
    const pkgs = "collectd collectd-mod-rrdtool collectd-mod-cpu collectd-mod-interface collectd-mod-memory collectd-mod-load collectd-mod-uptime rrdtool1";
    const inst = pm === "apk" ? `apk update && apk add ${pkgs}` : `opkg update && opkg install ${pkgs}`;
    await exec("sh", ["-c", inst]);
    await exec("sh", ["-c", "mkdir -p /tmp/rrd"]);
    await writeFile("/etc/collectd.conf", COLLECTD_CONF);
    await exec("sh", ["-c", "/etc/init.d/collectd enable; /etc/init.d/collectd restart"]);
    msg.value = "Kuruldu ve başlatıldı. Veri birikmesi için ~1 dakika bekleyip 'Yenile'ye basın.";
    await detect();
  } catch (e) { msg.value = "Kurulum hatası: " + e.message; }
  setupBusy.value = false;
}

watch([file, range], draw);
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="collectd-mod-rrdtool" title="İstatistikler (collectd + RRD)" @installed="detect" />

    <template v-else-if="installed">
      <!-- kurulum/başlat kartı: rrdtool yok veya veri yoksa -->
      <div v-if="!hasRrdtool || !fileOptions.length" class="mb-4 rounded-xl border border-line bg-white p-5">
        <h3 class="text-[15px] font-semibold">İstatistik toplama hazır değil</h3>
        <p class="mt-1 text-[13px] text-muted">
          <template v-if="!hasRrdtool"><b>rrdtool</b> ve RRD eklentisi eksik. </template>
          <template v-else>Henüz <b>/tmp/rrd</b> altında veri yok (collectd rrdtool eklentisiyle çalışmalı). </template>
          Aşağıdaki düğme gerekli paketleri kurar, çalışan bir <code class="font-mono">collectd.conf</code> yazar ve servisi başlatır.
        </p>
        <button @click="setup" :disabled="setupBusy"
          class="mt-3 flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
          <Download class="h-4 w-4" /> {{ setupBusy ? "Kuruluyor…" : "Kur ve Başlat" }}
        </button>
        <p v-if="msg" class="mt-3 text-[12.5px] text-sage">{{ msg }}</p>
      </div>

      <Panel title="İstatistik Grafiği" icon-name="TrendingUp">
        <template #actions>
          <div class="flex items-center gap-2">
            <div class="w-56"><SelectInput v-model="file" :options="fileOptions" /></div>
            <div class="w-36"><SelectInput v-model="range" :options="RANGES.map(r=>({value:r.value,label:r.label}))" /></div>
            <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="loadFiles">
              <RefreshCw class="h-3.5 w-3.5" :class="loading ? 'animate-spin' : ''" /> Yenile
            </button>
          </div>
        </template>
        <TimeChart v-if="ready && chartSeries.length" :series="chartSeries" :format="fmt" :height="280" />
        <p v-else class="py-10 text-center text-[13px] text-muted">
          {{ fileOptions.length ? (msg || "Metrik seçin.") : "Veri bekleniyor — yukarıdan kurulumu tamamlayın." }}
        </p>
      </Panel>

      <Panel title="collectd Yapılandırması" icon-name="Settings">
        <template #actions>
          <div class="flex gap-1.5">
            <button @click="showCfg = !showCfg" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off">{{ showCfg ? "Gizle" : "Düzenle" }}</button>
            <button v-if="showCfg" @click="saveCfg" class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95"><Save class="h-3.5 w-3.5" /> Kaydet</button>
          </div>
        </template>
        <textarea v-if="showCfg" v-model="cfg" rows="16" spellcheck="false"
          class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12px] leading-relaxed outline-none focus:border-sage"></textarea>
        <p v-else class="text-[12.5px] text-muted">collectd eklentileri <code class="font-mono">/etc/collectd.conf</code> üzerinden yönetilir; her eklenti <code class="font-mono">/tmp/rrd</code> altında RRD üretir.</p>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
