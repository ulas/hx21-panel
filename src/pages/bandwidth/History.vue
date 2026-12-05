<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { checkInstalled, pkgManager } from "../../lib/pkg";
import { exec } from "../../lib/exec";
import { RefreshCw, Plus, Download } from "lucide-vue-next";

// LuCI luci-app-vnstat2 yaklaşımı: arayüz/veri `vnstat --json`,
// grafikler `vnstati -i <arayüz> -<mod> -o -` (PNG) ile üretilir.
const installed = ref(null);     // vnstat
const hasVnstati = ref(false);   // vnstati (grafik üreteci)
const dbIfaces = ref([]);
const kerIfaces = ref([]);
const iface = ref("");
const addIface = ref("");
const mode = ref("-d");
const img = ref("");       // data:image/png;base64,...
const text = ref("");      // vnstati yoksa metin yedeği
const busy = ref(false);
const msg = ref("");
const MODES = [
  { value: "-s", label: "Özet" },
  { value: "-d", label: "Günlük" },
  { value: "-m", label: "Aylık" },
  { value: "-h", label: "Saatlik" },
  { value: "-y", label: "Yıllık" },
  { value: "-t", label: "En yoğun günler" },
];

async function detect() {
  installed.value = await checkInstalled({ bin: "vnstat" });
  if (installed.value) {
    hasVnstati.value = await checkInstalled({ bin: "vnstati" });
    await load();
  }
}
async function loadIfaces() {
  try {
    const k = await exec("sh", ["-c", "ls -1 /sys/class/net 2>/dev/null | grep -vE '^lo$'"]);
    kerIfaces.value = (k.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
  } catch { kerIfaces.value = []; }
  const valid = new Set(kerIfaces.value);
  let list = [];
  try {
    const r = await exec("sh", ["-c", "vnstat --json 2>/dev/null"]);
    const j = JSON.parse(r.stdout || "{}");
    if (j && Array.isArray(j.interfaces)) list = j.interfaces.map((i) => i.name).filter(Boolean);
  } catch { /* json yok */ }
  if (!list.length) {
    try {
      const r = await exec("sh", ["-c", "ls -1 /var/lib/vnstat 2>/dev/null | grep -vE '\\.(db|conf)$'"]);
      list = (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
    } catch { /* yok */ }
  }
  list = list.filter((n) => valid.has(n));
  dbIfaces.value = [...new Set(list)];
  if (dbIfaces.value.length) {
    if (!iface.value || !dbIfaces.value.includes(iface.value)) iface.value = dbIfaces.value[0];
  } else iface.value = "";
  if (!addIface.value && kerIfaces.value.length)
    addIface.value = kerIfaces.value.find((d) => d.startsWith("br-lan")) || kerIfaces.value[0];
}
async function load() {
  img.value = ""; text.value = "";
  await loadIfaces();
  if (!iface.value) return;
  if (hasVnstati.value) {
    try {
      const r = await exec("sh", ["-c", `vnstati -i "${iface.value}" ${mode.value} -o - 2>/dev/null | base64 -w0`]);
      const b64 = (r.stdout || "").replace(/\s/g, "");
      if (b64.startsWith("iVBOR")) img.value = "data:image/png;base64," + b64; // PNG imzası
      else text.value = "Grafik üretilemedi (henüz veri yok olabilir).";
    } catch (e) { text.value = "Hata: " + e.message; }
  } else {
    try {
      const r = await exec("sh", ["-c", `vnstat -i "${iface.value}" ${mode.value} 2>&1`]);
      text.value = r.stdout || "Veri yok.";
    } catch (e) { text.value = "Hata: " + e.message; }
  }
}
async function startMonitor() {
  if (!addIface.value) return;
  busy.value = true; msg.value = "İzleme başlatılıyor…";
  try {
    await exec("sh", ["-c", `vnstat --add -i "${addIface.value}" 2>/dev/null; /etc/init.d/vnstat enable; /etc/init.d/vnstat restart`]);
    msg.value = `${addIface.value} izlemeye alındı. Veri birikmesi birkaç dakika sürebilir.`;
    iface.value = addIface.value;
    await load();
  } catch (e) { msg.value = "Hata: " + e.message; }
  busy.value = false;
}
async function installVnstati() {
  busy.value = true; msg.value = "vnstati kuruluyor…";
  try {
    const pm = await pkgManager();
    await exec("sh", ["-c", pm === "apk" ? "apk update && apk add vnstati" : "opkg update && opkg install vnstati"]);
    hasVnstati.value = await checkInstalled({ bin: "vnstati" });
    msg.value = hasVnstati.value ? "vnstati kuruldu." : "Kurulamadı.";
    await load();
  } catch (e) { msg.value = "Hata: " + e.message; }
  busy.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="vnstat" title="Trafik Geçmişi (vnStat)" @installed="detect" />
    <template v-else-if="installed">
      <!-- izlenen arayüz yoksa -->
      <div v-if="!dbIfaces.length" class="mb-4 rounded-xl border border-line bg-white p-5">
        <h3 class="text-[15px] font-semibold">vnStat henüz veri toplamıyor</h3>
        <p class="mt-1 text-[13px] text-muted">İzlenecek arayüzü seçip başlatın.</p>
        <div class="mt-3 flex flex-wrap items-center gap-2">
          <div class="w-48"><SelectInput v-model="addIface" :options="kerIfaces" /></div>
          <button @click="startMonitor" :disabled="busy" class="flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
            <Plus class="h-4 w-4" /> {{ busy ? "Başlatılıyor…" : "İzlemeyi Başlat" }}
          </button>
        </div>
        <p v-if="msg" class="mt-3 text-[12.5px] text-sage">{{ msg }}</p>
      </div>

      <!-- vnstati yoksa: grafik için kur -->
      <div v-if="dbIfaces.length && !hasVnstati" class="mb-4 flex items-center justify-between rounded-lg border border-line bg-white px-4 py-3">
        <span class="text-[12.5px] text-muted">Grafikli görünüm için <code class="font-mono">vnstati</code> gerekli (LuCI de bunu kullanır).</span>
        <button @click="installVnstati" :disabled="busy" class="flex items-center gap-1.5 rounded-lg bg-acc px-3 py-1.5 text-[12.5px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
          <Download class="h-4 w-4" /> vnstati Kur
        </button>
      </div>

      <Panel title="Trafik Geçmişi" icon-name="TrendingUp">
        <template #actions>
          <div class="flex items-center gap-2">
            <div v-if="dbIfaces.length" class="w-40"><SelectInput v-model="iface" :options="dbIfaces" @update:model-value="load" /></div>
            <div class="w-40"><SelectInput v-model="mode" :options="MODES" @update:model-value="load" /></div>
            <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
              <RefreshCw class="h-3.5 w-3.5" /> Yenile
            </button>
          </div>
        </template>
        <div v-if="img" class="overflow-x-auto rounded-lg border border-line bg-white p-3">
          <img :src="img" alt="vnStat grafiği" class="max-w-full" />
        </div>
        <pre v-else class="max-h-[60vh] overflow-auto rounded-lg border border-line bg-off p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ text || (dbIfaces.length ? "Yükleniyor…" : "İzlenen arayüz yok — yukarıdan başlatın.") }}</pre>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
