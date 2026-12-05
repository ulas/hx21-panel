<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const installed = ref(null);
const ifaces = ref([]);
const status = ref("");

async function detect() {
  installed.value = await checkInstalled({ bin: "wg" });
  if (installed.value) load();
}
async function load() {
  try {
    const v = await uciGetAll("network");
    ifaces.value = sectionsOfType(v, "interface")
      .filter((i) => (i.proto || "") === "wireguard")
      .map((i) => ({ name: i[".name"], port: i.listen_port || "—", addr: Array.isArray(i.addresses) ? i.addresses.join(", ") : i.addresses || "—" }));
  } catch { ifaces.value = []; }
  try {
    const r = await exec("sh", ["-c", "wg show 2>/dev/null"]);
    status.value = r.stdout || "Aktif WireGuard arayüzü yok.";
  } catch (e) { status.value = "Hata: " + e.message; }
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="wireguard-tools" title="WireGuard" @installed="detect" />
    <template v-else-if="installed">
      <Panel title="WireGuard Arayüzleri" icon-name="Lock">
        <template #actions>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
            <RefreshCw class="h-3.5 w-3.5" /> Yenile
          </button>
        </template>
        <div class="overflow-x-auto">
          <table class="w-full text-[12.5px]">
            <thead><tr class="border-b border-line text-left text-muted">
              <th class="py-2 pr-3 font-semibold">Arayüz</th><th class="py-2 pr-3 font-semibold">Adres</th>
              <th class="py-2 font-semibold">Port</th>
            </tr></thead>
            <tbody>
              <tr v-for="i in ifaces" :key="i.name" class="border-b border-[#f4f2ec]">
                <td class="py-2 pr-3 font-mono">{{ i.name }}</td><td class="py-2 pr-3 font-mono">{{ i.addr }}</td>
                <td class="py-2">{{ i.port }}</td>
              </tr>
              <tr v-if="!ifaces.length"><td colspan="3" class="py-4 text-center text-muted">Tanımlı WireGuard arayüzü yok.</td></tr>
            </tbody>
          </table>
        </div>
      </Panel>
      <Panel title="Bağlantı Durumu (wg show)" icon-name="Activity">
        <pre class="max-h-[45vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off">{{ status }}</pre>
        <p class="mt-2 text-[12px] text-muted">Peer eklemek için Temel › Arayüzler ve Araçlar › Komut (uci) kullanılır.</p>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
