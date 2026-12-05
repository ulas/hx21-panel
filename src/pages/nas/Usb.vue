<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const mounts = ref([]);
const blocks = ref("");

async function load() {
  try {
    const r = await exec("sh", ["-c", "df -h | grep -E '/mnt|/overlay|/tmp/run' || true"]);
    mounts.value = (r.stdout || "").split("\n").filter(Boolean).map((l) => {
      const p = l.split(/\s+/);
      return { fs: p[0], size: p[1], used: p[2], avail: p[3], pct: p[4], mount: p[5] };
    });
    const b = await exec("sh", ["-c", "block info 2>/dev/null || echo '(block-mount kurulu değil)'"]);
    blocks.value = b.stdout || "";
  } catch { /* yoksay */ }
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Depolama / Bağlı Diskler" icon-name="HardDrive">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
          <RefreshCw class="h-3.5 w-3.5" /> Yenile
        </button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Bağlama noktası</th><th class="py-2 pr-3 font-semibold">Boyut</th>
            <th class="py-2 pr-3 font-semibold">Kullanılan</th><th class="py-2 pr-3 font-semibold">Boş</th>
            <th class="py-2 font-semibold">%</th>
          </tr></thead>
          <tbody>
            <tr v-for="(m, i) in mounts" :key="i" class="border-b border-[#f4f2ec]">
              <td class="py-2 pr-3 font-mono">{{ m.mount }}</td><td class="py-2 pr-3">{{ m.size }}</td>
              <td class="py-2 pr-3">{{ m.used }}</td><td class="py-2 pr-3">{{ m.avail }}</td>
              <td class="py-2">{{ m.pct }}</td>
            </tr>
            <tr v-if="!mounts.length"><td colspan="5" class="py-4 text-center text-muted">Bağlı disk bulunamadı.</td></tr>
          </tbody>
        </table>
      </div>
      <h4 class="mb-1 mt-4 text-[12.5px] font-semibold">Blok cihazları</h4>
      <pre class="max-h-[40vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11px] leading-relaxed text-off">{{ blocks }}</pre>
    </Panel>
  </div>
</template>
