<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { checkInstalled } from "../../lib/pkg";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const installed = ref(null);
const mode = ref("-d");
const out = ref("");
const MODES = [
  { value: "-d", label: "Günlük" },
  { value: "-m", label: "Aylık" },
  { value: "-t", label: "En yoğun günler" },
  { value: "-w", label: "Haftalık" },
];

async function detect() {
  installed.value = await checkInstalled({ bin: "vnstat" });
  if (installed.value) load();
}
async function load() {
  try {
    const r = await exec("sh", ["-c", `vnstat ${mode.value} 2>/dev/null`]);
    out.value = r.stdout || "Veri yok (vnstat henüz veri toplamamış olabilir).";
  } catch (e) { out.value = "Hata: " + e.message; }
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="vnstat" title="Trafik Geçmişi (vnStat)" @installed="detect" />
    <Panel v-else-if="installed" title="Trafik Geçmişi" icon-name="TrendingUp">
      <template #actions>
        <div class="flex items-center gap-2">
          <div class="w-40"><SelectInput v-model="mode" :options="MODES" @update:model-value="load" /></div>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
            <RefreshCw class="h-3.5 w-3.5" /> Yenile
          </button>
        </div>
      </template>
      <pre class="max-h-[60vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off">{{ out }}</pre>
    </Panel>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
