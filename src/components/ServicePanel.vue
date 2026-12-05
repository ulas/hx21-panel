<script setup>
import { ref, onMounted } from "vue";
import Panel from "./Panel.vue";
import PkgHint from "./PkgHint.vue";
import { checkInstalled } from "../lib/pkg";
import { exec } from "../lib/exec";
import { Play, Square, RefreshCw } from "lucide-vue-next";

const props = defineProps({
  pkg: { type: String, required: true },
  title: { type: String, required: true },
  iconName: { type: String, default: "Box" },
  config: { type: String, default: "" },
  bin: { type: String, default: "" },
  service: { type: String, required: true }, // /etc/init.d/<service>
  statusCmd: { type: String, default: "" },
  note: { type: String, default: "" },
});

const installed = ref(null);
const running = ref(null);
const status = ref("");
const busy = ref(false);
const msg = ref("");

async function detect() {
  installed.value = await checkInstalled({ config: props.config, bin: props.bin || props.service });
  if (installed.value) refresh();
}
async function refresh() {
  try {
    const r = await exec("sh", ["-c", `/etc/init.d/${props.service} status 2>/dev/null; echo "[rc=$?]"`]);
    const t = r.stdout || "";
    running.value = /running|active/i.test(t) && !/not running|inactive/i.test(t);
    const s = props.statusCmd
      ? await exec("sh", ["-c", props.statusCmd])
      : null;
    status.value = s ? (s.stdout || s.stderr || "") : t;
  } catch (e) { status.value = "Durum alınamadı: " + e.message; }
}
async function action(kind) {
  busy.value = true; msg.value = "";
  const cmd = {
    start: `/etc/init.d/${props.service} enable; /etc/init.d/${props.service} start`,
    stop: `/etc/init.d/${props.service} stop; /etc/init.d/${props.service} disable`,
    restart: `/etc/init.d/${props.service} restart`,
  }[kind];
  try { await exec("sh", ["-c", cmd]); msg.value = "Tamam."; await refresh(); }
  catch (e) { msg.value = "Hata: " + e.message; }
  busy.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" :pkg="pkg" :title="title" @installed="detect" />
    <Panel v-else-if="installed" :title="title" :icon-name="iconName">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="refresh">
          <RefreshCw class="h-3.5 w-3.5" /> Yenile
        </button>
      </template>
      <div class="mb-3 flex items-center gap-3">
        <span class="text-[13px]">Durum:</span>
        <span class="flex items-center gap-1.5 text-[13px] font-semibold" :class="running ? 'text-sage' : 'text-muted'">
          <span class="h-2.5 w-2.5 rounded-full" :class="running ? 'bg-sage' : 'bg-track'"></span>
          {{ running === null ? "—" : running ? "Çalışıyor" : "Durdu" }}
        </span>
      </div>
      <div class="mb-3 flex flex-wrap gap-2">
        <button @click="action('start')" :disabled="busy" class="flex items-center gap-1.5 rounded-lg bg-acc px-3 py-1.5 text-[12.5px] font-semibold text-off hover:opacity-95 disabled:opacity-60"><Play class="h-3.5 w-3.5" /> Başlat / Etkinleştir</button>
        <button @click="action('restart')" :disabled="busy" class="flex items-center gap-1.5 rounded-lg border border-line px-3 py-1.5 text-[12.5px] font-semibold hover:bg-off disabled:opacity-60"><RefreshCw class="h-3.5 w-3.5" /> Yeniden Başlat</button>
        <button @click="action('stop')" :disabled="busy" class="flex items-center gap-1.5 rounded-lg border border-danger px-3 py-1.5 text-[12.5px] font-semibold text-danger hover:bg-[#fbf1ec] disabled:opacity-60"><Square class="h-3.5 w-3.5" /> Durdur</button>
        <span v-if="msg" class="self-center text-[12px] text-muted">{{ msg }}</span>
      </div>
      <pre v-if="status" class="max-h-[45vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off">{{ status }}</pre>
      <p class="mt-3 text-[12px] text-muted">
        {{ note || "Ayrıntılı yapılandırma için Araçlar › Komut üzerinden uci / dosya düzenleyebilirsiniz." }}
      </p>
    </Panel>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
