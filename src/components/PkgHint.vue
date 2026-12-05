<script setup>
import { ref, onMounted } from "vue";
import { pkgManager, installLine, installPkg } from "../lib/pkg";
import { Package, Download } from "lucide-vue-next";

const props = defineProps({
  pkg: { type: String, required: true },
  title: { type: String, default: "" },
});
const emit = defineEmits(["installed"]);

const cmd = ref("");
const busy = ref(false);
const msg = ref("");
const err = ref(false);

onMounted(async () => {
  cmd.value = installLine(await pkgManager(), props.pkg);
});

async function doInstall() {
  busy.value = true; msg.value = "Kuruluyor… (birkaç dakika sürebilir)"; err.value = false;
  try {
    const r = await installPkg(props.pkg);
    if (r.code === 0) { msg.value = "Kuruldu. Sayfa yenileniyor…"; emit("installed"); }
    else { err.value = true; msg.value = "Kurulum başarısız: " + (r.stderr || r.stdout || "hata"); }
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
</script>

<template>
  <div class="rounded-xl border border-dashed border-line bg-white p-8 text-center">
    <div class="mx-auto mb-3 flex h-12 w-12 items-center justify-center rounded-xl bg-off">
      <Package class="h-6 w-6 text-sage" />
    </div>
    <h3 class="text-[15px] font-semibold text-ink">{{ title || "Paket gerekli" }}</h3>
    <p class="mx-auto mt-1 max-w-md text-[13px] text-muted">
      Bu özellik için <code class="rounded bg-off px-1.5 py-0.5 font-mono text-ink">{{ pkg }}</code> paketi kurulu değil.
    </p>
    <pre class="mx-auto mt-3 max-w-md overflow-x-auto rounded-lg bg-ink/95 px-3 py-2 text-left font-mono text-[12px] text-off">{{ cmd }}</pre>
    <button
      @click="doInstall" :disabled="busy"
      class="mx-auto mt-4 flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
    ><Download class="h-4 w-4" /> {{ busy ? "Kuruluyor…" : "Şimdi Kur" }}</button>
    <p v-if="msg" class="mt-3 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
  </div>
</template>
