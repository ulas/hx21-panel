<script setup>
import { ref, onMounted, onBeforeUnmount } from "vue";
import Panel from "../../components/Panel.vue";
import Field from "../../components/Field.vue";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const count = ref("—");
const max = ref("—");
const rows = ref([]);
let timer = null;

function parse(line) {
  // nf_conntrack satırı: ... proto ... src=.. dst=.. ...
  const proto = (line.match(/\b(tcp|udp|icmp)\b/) || [])[1] || "";
  const srcs = [...line.matchAll(/src=(\S+)/g)].map((m) => m[1]);
  const dsts = [...line.matchAll(/dst=(\S+)/g)].map((m) => m[1]);
  const spts = [...line.matchAll(/sport=(\S+)/g)].map((m) => m[1]);
  const dpts = [...line.matchAll(/dport=(\S+)/g)].map((m) => m[1]);
  return {
    proto,
    src: srcs[0] ? `${srcs[0]}${spts[0] ? ":" + spts[0] : ""}` : "",
    dst: dsts[0] ? `${dsts[0]}${dpts[0] ? ":" + dpts[0] : ""}` : "",
  };
}

async function load() {
  try {
    const c = await exec("sh", ["-c", "cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null; echo ---; cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null"]);
    const [cc, mm] = (c.stdout || "").split("---");
    count.value = (cc || "").trim() || "—";
    max.value = (mm || "").trim() || "—";
    const r = await exec("sh", ["-c", "head -n 60 /proc/net/nf_conntrack 2>/dev/null || conntrack -L 2>/dev/null | head -n 60"]);
    rows.value = (r.stdout || "").split("\n").filter(Boolean).map(parse).filter((x) => x.src);
  } catch { /* yoksay */ }
}
onMounted(() => { load(); timer = setInterval(load, 5000); });
onBeforeUnmount(() => clearInterval(timer));
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Bağlantı Takibi (Conntrack)" icon-name="Share2">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
          <RefreshCw class="h-3.5 w-3.5" /> Yenile
        </button>
      </template>
      <div class="mb-3 flex gap-8">
        <Field label="Aktif bağlantı" :value="count" />
        <Field label="Maksimum" :value="max" />
      </div>
      <div class="max-h-[55vh] overflow-auto">
        <table class="w-full text-[12px]">
          <thead class="sticky top-0 bg-white"><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Proto</th>
            <th class="py-2 pr-3 font-semibold">Kaynak</th>
            <th class="py-2 font-semibold">Hedef</th>
          </tr></thead>
          <tbody>
            <tr v-for="(r, i) in rows" :key="i" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3 uppercase">{{ r.proto }}</td>
              <td class="py-1.5 pr-3 font-mono">{{ r.src }}</td>
              <td class="py-1.5 font-mono">{{ r.dst }}</td>
            </tr>
            <tr v-if="!rows.length"><td colspan="3" class="py-4 text-center text-muted">Veri yok.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>
  </div>
</template>
