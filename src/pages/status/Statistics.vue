<script setup>
import { ref, computed, onMounted, watch } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import TimeChart from "../../components/TimeChart.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { checkInstalled } from "../../lib/pkg";
import { listRrd, rrdExport, RANGES } from "../../lib/rrd";
import { exec, readFile, writeFile } from "../../lib/exec";
import { RefreshCw, Save } from "lucide-vue-next";

const installed = ref(null);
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

function humanize(v) {
  const a = Math.abs(v);
  if (a >= 1e9) return (v / 1e9).toFixed(1) + "G";
  if (a >= 1e6) return (v / 1e6).toFixed(1) + "M";
  if (a >= 1e3) return (v / 1e3).toFixed(1) + "k";
  if (a >= 1) return v.toFixed(0);
  return v.toFixed(2);
}
const fmt = computed(() => {
  const rate = /octets|bitrate|if_/.test(file.value);
  return (v) => humanize(v) + (rate ? "/s" : "");
});

async function detect() {
  installed.value = await checkInstalled({ config: "collectd", bin: "collectd" });
  if (installed.value) {
    const r = await exec("sh", ["-c", "command -v rrdtool >/dev/null && echo 1 || echo 0"]);
    hasRrdtool.value = (r.stdout || "").includes("1");
    await loadFiles();
    try { cfg.value = await readFile("/etc/collectd.conf"); } catch { cfg.value = ""; }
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
    chartSeries.value = d.series.filter((s) => s.data.some((v) => v !== 0)).length
      ? d.series
      : d.series; // boş olsa da göster
    if (!d.series.length) msg.value = "Bu metrik için veri yok.";
    else msg.value = "";
  } catch (e) { msg.value = "Hata: " + e.message; }
  loading.value = false;
}
async function saveCfg() {
  try { await writeFile("/etc/collectd.conf", cfg.value); await exec("sh", ["-c", "/etc/init.d/collectd restart"]).catch(() => {}); msg.value = "collectd.conf kaydedildi ve yeniden başlatıldı."; }
  catch (e) { msg.value = "Hata: " + e.message; }
}
watch([file, range], draw);
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="collectd-mod-rrdtool" title="İstatistikler (collectd + RRD)" @installed="detect" />
    <template v-else-if="installed">
      <div v-if="!hasRrdtool" class="mb-3 rounded-lg border border-danger bg-[#fbf1ec] px-4 py-2.5 text-[12.5px] text-danger">
        <b>rrdtool</b> kurulu değil. Grafikler için gerekli: <code class="font-mono">opkg install rrdtool1</code> (veya apk) ve <code class="font-mono">collectd-mod-rrdtool</code>.
      </div>

      <Panel title="İstatistik Grafiği" icon-name="TrendingUp">
        <template #actions>
          <div class="flex items-center gap-2">
            <div class="w-56"><SelectInput v-model="file" :options="fileOptions" /></div>
            <div class="w-36"><SelectInput v-model="range" :options="RANGES.map(r=>({value:r.value,label:r.label}))" /></div>
            <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="draw">
              <RefreshCw class="h-3.5 w-3.5" :class="loading ? 'animate-spin' : ''" /> Yenile
            </button>
          </div>
        </template>
        <TimeChart v-if="chartSeries.length" :series="chartSeries" :format="fmt" :height="260" />
        <p v-else class="py-8 text-center text-[13px] text-muted">
          {{ fileOptions.length ? (msg || "Metrik seçin.") : "RRD verisi yok. collectd'nin rrdtool eklentisi veri toplamaya başlamalı (/tmp/rrd)." }}
        </p>
      </Panel>

      <Panel title="collectd Yapılandırması" icon-name="Settings">
        <template #actions>
          <div class="flex gap-1.5">
            <button @click="showCfg = !showCfg" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off">{{ showCfg ? "Gizle" : "Düzenle" }}</button>
            <button v-if="showCfg" @click="saveCfg" class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95"><Save class="h-3.5 w-3.5" /> Kaydet</button>
          </div>
        </template>
        <textarea v-if="showCfg" v-model="cfg" rows="14" spellcheck="false"
          class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12px] leading-relaxed outline-none focus:border-sage"></textarea>
        <p v-else class="text-[12.5px] text-muted">collectd eklentilerini (cpu, memory, interface, load, df…) <code class="font-mono">/etc/collectd.conf</code> üzerinden yönetin. Her eklenti <code class="font-mono">/tmp/rrd</code> altında RRD üretir ve yukarıda grafiklenir.</p>
        <p v-if="msg" class="mt-2 text-[12.5px] text-sage">{{ msg }}</p>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
