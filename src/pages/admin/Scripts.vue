<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { readFile, writeFile } from "../../lib/exec";
import { Save } from "lucide-vue-next";

const text = ref("");
const msg = ref("");
const err = ref(false);
const busy = ref(false);
const PATH = "/etc/rc.local";

async function load() {
  try { text.value = await readFile(PATH); }
  catch { text.value = "# Açılışta çalışacak komutlar 'exit 0' satırından ÖNCE eklenir\n\nexit 0\n"; }
}
async function save() {
  busy.value = true; msg.value = "";
  try {
    await writeFile(PATH, text.value);
    err.value = false; msg.value = "Kaydedildi. Değişiklikler sonraki açılışta uygulanır.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Açılış Betiği (rc.local)" icon-name="FileCode">
      <template #actions>
        <button @click="save" :disabled="busy"
          class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
          <Save class="h-3.5 w-3.5" /> Kaydet
        </button>
      </template>
      <textarea v-model="text" rows="16" spellcheck="false"
        class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] leading-relaxed outline-none focus:border-sage"></textarea>
      <p v-if="msg" class="mt-2 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
    </Panel>
  </div>
</template>
