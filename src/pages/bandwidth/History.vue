<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { checkInstalled } from "../../lib/pkg";
import { exec } from "../../lib/exec";
import { RefreshCw, Plus } from "lucide-vue-next";

const installed = ref(null);
const dbIfaces = ref([]);   // vnstat veritabanındaki arayüzler
const kerIfaces = ref([]);  // çekirdekteki arayüzler (izlemeye eklemek için)
const iface = ref("");
const addIface = ref("");
const mode = ref("-d");
const out = ref("");
const busy = ref(false);
const msg = ref("");
const MODES = [
  { value: "-d", label: "Günlük" },
  { value: "-m", label: "Aylık" },
  { value: "-w", label: "Haftalık" },
  { value: "-h", label: "Saatlik" },
  { value: "-t", label: "En yoğun günler" },
];

function parseIfaces(s) {
  // "Available interfaces: eth1 br-lan" veya satır satır
  const t = (s || "").replace(/Available interfaces:/i, " ");
  return t.split(/[\s,]+/).map((x) => x.trim()).filter((x) => x && x !== "None");
}

async function detect() {
  installed.value = await checkInstalled({ bin: "vnstat" });
  if (installed.value) await load();
}
async function loadIfaces() {
  try {
    const r = await exec("sh", ["-c", "vnstat --dbiflist 2>/dev/null"]);
    dbIfaces.value = parseIfaces(r.stdout);
  } catch { dbIfaces.value = []; }
  try {
    const k = await exec("sh", ["-c", "ls -1 /sys/class/net 2>/dev/null | grep -vE '^lo$'"]);
    kerIfaces.value = (k.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
  } catch { kerIfaces.value = []; }
  if (dbIfaces.value.length && !iface.value) iface.value = dbIfaces.value[0];
  if (!addIface.value && kerIfaces.value.length)
    addIface.value = kerIfaces.value.find((d) => d.startsWith("br-lan")) || kerIfaces.value[0];
}
async function load() {
  await loadIfaces();
  if (!iface.value) { out.value = ""; return; }
  try {
    const r = await exec("sh", ["-c", `vnstat -i "${iface.value}" ${mode.value} 2>&1`]);
    out.value = r.stdout || "Veri yok.";
  } catch (e) { out.value = "Hata: " + e.message; }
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
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="vnstat" title="Trafik Geçmişi (vnStat)" @installed="detect" />
    <template v-else-if="installed">
      <!-- izlenen arayüz yoksa: başlatma kartı -->
      <div v-if="!dbIfaces.length" class="mb-4 rounded-xl border border-line bg-white p-5">
        <h3 class="text-[15px] font-semibold">vnStat henüz veri toplamıyor</h3>
        <p class="mt-1 text-[13px] text-muted">İzlenecek arayüzü seçip başlatın. vnStat o arayüzün günlük/aylık trafiğini biriktirmeye başlar.</p>
        <div class="mt-3 flex flex-wrap items-center gap-2">
          <div class="w-48"><SelectInput v-model="addIface" :options="kerIfaces" /></div>
          <button @click="startMonitor" :disabled="busy"
            class="flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
            <Plus class="h-4 w-4" /> {{ busy ? "Başlatılıyor…" : "İzlemeyi Başlat" }}
          </button>
        </div>
        <p v-if="msg" class="mt-3 text-[12.5px] text-sage">{{ msg }}</p>
      </div>

      <Panel title="Trafik Geçmişi" icon-name="TrendingUp">
        <template #actions>
          <div class="flex items-center gap-2">
            <div v-if="dbIfaces.length" class="w-40"><SelectInput v-model="iface" :options="dbIfaces" @update:model-value="load" /></div>
            <div class="w-36"><SelectInput v-model="mode" :options="MODES" @update:model-value="load" /></div>
            <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
              <RefreshCw class="h-3.5 w-3.5" /> Yenile
            </button>
          </div>
        </template>
        <pre class="max-h-[60vh] overflow-auto rounded-lg border border-line bg-off p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ out || "İzlenen arayüz yok — yukarıdan başlatın." }}</pre>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
