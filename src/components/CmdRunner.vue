<script setup>
import { ref } from "vue";
import Panel from "./Panel.vue";
import { exec } from "../lib/exec";
import { Play } from "lucide-vue-next";

const props = defineProps({
  title: String,
  iconName: String,
  label: { type: String, default: "Hedef" },
  placeholder: String,
  value: { type: String, default: "" },
  command: String, // örn. "ping"
  buildParams: Function, // (host) => [params]
});

const host = ref(props.value);
const out = ref("");
const running = ref(false);

async function run() {
  if (!host.value.trim()) return;
  running.value = true;
  out.value = "Çalışıyor…";
  try {
    const r = await exec(props.command, props.buildParams(host.value.trim()));
    out.value = (r.stdout || "") + (r.stderr ? "\n" + r.stderr : "") || "(çıktı yok)";
  } catch (e) {
    out.value = "Hata: " + e.message + "\n(Komut/paket kurulu olmayabilir.)";
  }
  running.value = false;
}
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel :title="title" :icon-name="iconName">
      <div class="flex flex-wrap items-end gap-3">
        <div>
          <label class="mb-1 block text-[12px] text-muted">{{ label }}</label>
          <input
            v-model="host"
            :placeholder="placeholder"
            @keyup.enter="run"
            class="w-72 rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
          />
        </div>
        <button
          @click="run"
          :disabled="running"
          class="flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
        >
          <Play class="h-4 w-4" /> {{ running ? "Çalışıyor…" : "Çalıştır" }}
        </button>
      </div>
      <pre
        v-if="out"
        class="mt-4 max-h-[55vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off"
      >{{ out }}</pre>
    </Panel>
  </div>
</template>
