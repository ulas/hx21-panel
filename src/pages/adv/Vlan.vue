<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const bridgeVlan = ref("");
const devices = ref("");

async function load() {
  try {
    const r = await exec("sh", ["-c", "bridge vlan show 2>/dev/null || echo '(bridge-vlan desteklenmiyor)'"]);
    bridgeVlan.value = r.stdout || "";
    const d = await exec("sh", ["-c", "ls -1 /sys/class/net 2>/dev/null | grep -E '^(eth|lan|wan|br-)' | tr '\\n' ' '"]);
    devices.value = (d.stdout || "").trim();
  } catch { /* yoksay */ }
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="VLAN / Switch" icon-name="Network">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
          <RefreshCw class="h-3.5 w-3.5" /> Yenile
        </button>
      </template>
      <p class="mb-2 text-[12.5px] text-muted">Arayüzler: <span class="font-mono text-ink">{{ devices || "—" }}</span></p>
      <h4 class="mb-1 text-[12.5px] font-semibold">Bridge VLAN tablosu</h4>
      <pre class="max-h-[50vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off">{{ bridgeVlan }}</pre>
      <p class="mt-2 text-[12px] text-muted">
        Modern OpenWrt (DSA) VLAN'ları <code class="font-mono">network</code> yapılandırmasındaki
        <code class="font-mono">bridge-vlan</code> bölümleriyle tanımlanır. Düzenleme için Temel › Arayüzler ve Araçlar › Komut kullanın.
      </p>
    </Panel>
  </div>
</template>
