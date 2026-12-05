<script setup>
import { ref, onMounted } from "vue";
import Panel from "./Panel.vue";
import PkgHint from "./PkgHint.vue";
import { checkInstalled } from "../lib/pkg";
import { exec, readFile, writeFile } from "../lib/exec";
import { Play, Square, RotateCw, RefreshCw, Save } from "lucide-vue-next";

// Dosya-tabanlı servisler için: config dosyalarını düzenle + servis kontrol.
const props = defineProps({
  pkg: { type: String, required: true },
  title: { type: String, required: true },
  iconName: { type: String, default: "Lock" },
  config: { type: String, default: "" },
  bin: { type: String, default: "" },
  service: { type: String, required: true },
  files: { type: Array, default: () => [] }, // [{label, path}]
  statusCmd: { type: String, default: "" },
  reloadCmd: { type: String, default: "" },
  note: { type: String, default: "" },
});

const installed = ref(null);
const running = ref(null);
const status = ref("");
const contents = ref({});
const busy = ref(false);
const msg = ref("");
const err = ref(false);

async function detect() {
  installed.value = await checkInstalled({ config: props.config, bin: props.bin || props.service });
  if (installed.value) { loadFiles(); refresh(); }
}
async function loadFiles() {
  for (const f of props.files) {
    try { contents.value[f.path] = await readFile(f.path); }
    catch { contents.value[f.path] = ""; }
  }
}
async function refresh() {
  try {
    const t = await exec("sh", ["-c", `/etc/init.d/${props.service} status 2>/dev/null; echo "[rc=$?]"`]);
    running.value = /running|active/i.test(t.stdout || "") && !/not running|inactive/i.test(t.stdout || "");
    if (props.statusCmd) { const s = await exec("sh", ["-c", props.statusCmd]); status.value = s.stdout || s.stderr || ""; }
    else status.value = t.stdout || "";
  } catch (e) { status.value = "Durum alınamadı: " + e.message; }
}
async function svc(action) {
  busy.value = true; msg.value = "";
  const cmd = {
    start: `/etc/init.d/${props.service} enable; /etc/init.d/${props.service} start`,
    stop: `/etc/init.d/${props.service} stop; /etc/init.d/${props.service} disable`,
    restart: `/etc/init.d/${props.service} restart`,
  }[action];
  try { await exec("sh", ["-c", cmd]); msg.value = `${action} tamam.`; await refresh(); }
  catch (e) { msg.value = "Hata: " + e.message; }
  busy.value = false;
}
async function saveFile(f) {
  busy.value = true; msg.value = "";
  try {
    await writeFile(f.path, contents.value[f.path] ?? "");
    const rc = props.reloadCmd || `/etc/init.d/${props.service} restart`;
    await exec("sh", ["-c", rc]).catch(() => {});
    err.value = false; msg.value = `${f.label} kaydedildi.`; await refresh();
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" :pkg="pkg" :title="title" @installed="detect" />
    <template v-else-if="installed">
      <Panel :title="title" :icon-name="iconName">
        <template #actions>
          <div class="flex items-center gap-1.5">
            <button @click="svc('start')" :disabled="busy" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off"><Play class="inline h-3.5 w-3.5" /> Başlat</button>
            <button @click="svc('restart')" :disabled="busy" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off"><RotateCw class="inline h-3.5 w-3.5" /></button>
            <button @click="svc('stop')" :disabled="busy" class="rounded-md border border-danger px-2.5 py-1 text-[11.5px] text-danger hover:bg-off"><Square class="inline h-3.5 w-3.5" /> Durdur</button>
          </div>
        </template>
        <div class="mb-1 flex items-center gap-2 text-[13px]">
          Durum:
          <span class="flex items-center gap-1.5 font-semibold" :class="running ? 'text-sage' : 'text-muted'">
            <span class="h-2.5 w-2.5 rounded-full" :class="running ? 'bg-sage' : 'bg-track'"></span>
            {{ running === null ? "—" : running ? "Çalışıyor" : "Durdu" }}
          </span>
        </div>
        <p v-if="msg" class="text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
      </Panel>

      <Panel v-for="f in files" :key="f.path" :title="f.label" icon-name="FileCode">
        <template #actions>
          <button @click="saveFile(f)" :disabled="busy" class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95 disabled:opacity-60"><Save class="h-3.5 w-3.5" /> Kaydet</button>
        </template>
        <textarea v-model="contents[f.path]" rows="14" spellcheck="false"
          class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12px] leading-relaxed outline-none focus:border-sage"></textarea>
        <p class="mt-1 text-[11.5px] text-muted font-mono">{{ f.path }}</p>
      </Panel>

      <Panel v-if="statusCmd" title="Durum / Günlük" icon-name="Activity">
        <template #actions>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="refresh"><RefreshCw class="h-3.5 w-3.5" /> Yenile</button>
        </template>
        <pre class="max-h-[40vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ status }}</pre>
      </Panel>

      <p class="mx-auto max-w-[1120px] text-[12px] text-muted">{{ note }}</p>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
