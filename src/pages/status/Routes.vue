<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const v4 = ref([]); const v6 = ref([]); const neigh = ref([]);
function parse(line){ return line.trim(); }
async function load(){
  try{
    const r4 = await exec("sh",["-c","ip -4 route 2>/dev/null"]);
    v4.value = (r4.stdout||"").split("\n").filter(Boolean);
    const r6 = await exec("sh",["-c","ip -6 route 2>/dev/null | head -40"]);
    v6.value = (r6.stdout||"").split("\n").filter(Boolean);
    const rn = await exec("sh",["-c","ip neigh 2>/dev/null | head -60"]);
    neigh.value = (rn.stdout||"").split("\n").filter(Boolean);
  }catch{/*yoksay*/}
}
onMounted(load);
</script>
<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="IPv4 Yönlendirme Tablosu" icon-name="Route">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load"><RefreshCw class="h-3.5 w-3.5" /> Yenile</button>
      </template>
      <pre class="max-h-[32vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ v4.join('\n') || '—' }}</pre>
    </Panel>
    <Panel title="IPv6 Yönlendirme Tablosu" icon-name="Route">
      <pre class="max-h-[32vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ v6.join('\n') || '—' }}</pre>
    </Panel>
    <Panel title="Komşu Tablosu (ARP / NDP)" icon-name="Share2">
      <pre class="max-h-[32vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ neigh.join('\n') || '—' }}</pre>
    </Panel>
  </div>
</template>
