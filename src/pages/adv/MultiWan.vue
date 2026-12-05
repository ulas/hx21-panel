<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import { checkInstalled } from "../../lib/pkg";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const installed = ref(null);
const status = ref("");

async function detect() {
  installed.value = await checkInstalled({ config: "mwan3", bin: "mwan3" });
  if (installed.value) load();
}
async function load() {
  try {
    const r = await exec("sh", ["-c", "mwan3 status 2>/dev/null"]);
    status.value = r.stdout || "Durum alınamadı.";
  } catch (e) { status.value = "Hata: " + e.message; }
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="mwan3" title="Çoklu WAN (MultiWAN)" @installed="detect" />
    <Panel v-else-if="installed" title="MultiWAN Durumu" icon-name="Split">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
          <RefreshCw class="h-3.5 w-3.5" /> Yenile
        </button>
      </template>
      <pre class="max-h-[60vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off">{{ status }}</pre>
      <p class="mt-2 text-[12px] text-muted">Üye/politika/kural düzenlemesi için Araçlar › Komut üzerinden <code class="font-mono">uci</code> kullanın.</p>
    </Panel>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
