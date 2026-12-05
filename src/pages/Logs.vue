<script setup>
import { ref, onMounted } from "vue";
import Panel from "../components/Panel.vue";
import { logread, dmesg } from "../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const tab = ref("sys");
const text = ref("");
const loading = ref(false);

async function load() {
  loading.value = true;
  try {
    text.value = tab.value === "sys" ? await logread() : await dmesg();
  } catch (e) {
    text.value = "Günlük okunamadı: " + e.message;
  }
  loading.value = false;
}
function sw(t) {
  tab.value = t;
  load();
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Günlükler" icon-name="ScrollText">
      <template #actions>
        <button
          class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off"
          @click="load"
        >
          <RefreshCw class="h-3.5 w-3.5" :class="loading ? 'animate-spin' : ''" /> Yenile
        </button>
      </template>

      <div class="mb-3 flex gap-2">
        <button
          class="rounded-lg px-3 py-1.5 text-[12.5px] font-medium"
          :class="tab === 'sys' ? 'bg-beige text-ink' : 'text-ink/60 hover:bg-off'"
          @click="sw('sys')"
        >
          Sistem Günlüğü
        </button>
        <button
          class="rounded-lg px-3 py-1.5 text-[12.5px] font-medium"
          :class="tab === 'kern' ? 'bg-beige text-ink' : 'text-ink/60 hover:bg-off'"
          @click="sw('kern')"
        >
          Çekirdek (dmesg)
        </button>
      </div>

      <pre
        class="max-h-[60vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off"
      >{{ text || (loading ? "Yükleniyor…" : "(boş)") }}</pre>
    </Panel>
  </div>
</template>
