<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { readFile, writeFile, exec } from "../../lib/exec";
import { Save } from "lucide-vue-next";

const text = ref("");
const msg = ref("");
const err = ref(false);
const busy = ref(false);
const PATH = "/etc/crontabs/root";

async function load() {
  try { text.value = await readFile(PATH); }
  catch { text.value = ""; }
}
async function save() {
  busy.value = true; msg.value = "";
  try {
    await writeFile(PATH, text.value.endsWith("\n") ? text.value : text.value + "\n");
    await exec("sh", ["-c", "/etc/init.d/cron enable; /etc/init.d/cron restart"]).catch(() => {});
    err.value = false; msg.value = "Kaydedildi, cron yeniden başlatıldı.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Zamanlanmış Görevler (crontab)" icon-name="Clock">
      <template #actions>
        <button @click="save" :disabled="busy"
          class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
          <Save class="h-3.5 w-3.5" /> Kaydet
        </button>
      </template>
      <p class="mb-2 text-[12px] text-muted">Biçim: <code class="font-mono">dakika saat gün ay haftagünü komut</code> — örn. <code class="font-mono">0 4 * * * /sbin/reboot</code></p>
      <textarea v-model="text" rows="14" spellcheck="false"
        class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] leading-relaxed outline-none focus:border-sage"></textarea>
      <p v-if="msg" class="mt-2 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
    </Panel>
  </div>
</template>
