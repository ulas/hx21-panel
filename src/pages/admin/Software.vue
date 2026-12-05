<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { pkgManager, installLine } from "../../lib/pkg";
import { exec } from "../../lib/exec";
import { RefreshCw, Download, Trash2, Search } from "lucide-vue-next";

const pm = ref("opkg");
const installed = ref([]);
const query = ref("");
const results = ref([]);
const installName = ref("");
const busy = ref(false);
const msg = ref("");
const err = ref(false);
const loadingList = ref(false);

async function loadInstalled() {
  loadingList.value = true;
  try {
    const cmd = pm.value === "apk"
      ? "apk list -I 2>/dev/null | awk '{print $1}' | sed 's/-[0-9].*//' | sort -u"
      : "opkg list-installed 2>/dev/null | awk '{print $1}' | sort";
    const r = await exec("sh", ["-c", cmd]);
    installed.value = (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
  } catch (e) { msg.value = "Liste alınamadı: " + e.message; err.value = true; }
  loadingList.value = false;
}
async function search() {
  if (!query.value.trim()) return;
  busy.value = true; msg.value = ""; results.value = [];
  try {
    const q = query.value.trim().replace(/[^a-zA-Z0-9._+-]/g, "");
    const cmd = pm.value === "apk"
      ? `apk search "${q}" 2>/dev/null | sed 's/-[0-9].*//' | sort -u | head -60`
      : `opkg list 2>/dev/null | grep -i "${q}" | awk '{print $1}' | head -60`;
    const r = await exec("sh", ["-c", cmd]);
    results.value = (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
    if (!results.value.length) msg.value = "Sonuç yok.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
async function doUpdate() {
  busy.value = true; msg.value = "Paket listesi güncelleniyor…"; err.value = false;
  try {
    await exec("sh", ["-c", pm.value === "apk" ? "apk update" : "opkg update"]);
    msg.value = "Paket listesi güncellendi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
async function install(name) {
  const n = (name || installName.value).trim();
  if (!n) return;
  busy.value = true; msg.value = `${n} kuruluyor…`; err.value = false;
  try {
    const r = await exec("sh", ["-c", installLine(pm.value, n.replace(/[^a-zA-Z0-9._+-]/g, ""))]);
    if (r.code === 0) { msg.value = `${n} kuruldu.`; installName.value = ""; await loadInstalled(); }
    else { err.value = true; msg.value = "Kurulamadı: " + (r.stderr || r.stdout); }
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}
async function remove(name) {
  if (!confirm(`${name} kaldırılsın mı?`)) return;
  busy.value = true; msg.value = `${name} kaldırılıyor…`; err.value = false;
  try {
    const cmd = pm.value === "apk" ? `apk del ${name}` : `opkg remove ${name}`;
    const r = await exec("sh", ["-c", cmd]);
    if (r.code === 0) { msg.value = `${name} kaldırıldı.`; await loadInstalled(); }
    else { err.value = true; msg.value = "Kaldırılamadı: " + (r.stderr || r.stdout); }
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}

onMounted(async () => { pm.value = await pkgManager(); loadInstalled(); });
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Paket Yönetimi" icon-name="Package">
      <template #actions>
        <div class="flex items-center gap-2">
          <span class="rounded bg-off px-2 py-0.5 text-[11px] text-muted">{{ pm }}</span>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="doUpdate" :disabled="busy">
            <RefreshCw class="h-3.5 w-3.5" /> Listeyi Güncelle
          </button>
        </div>
      </template>

      <div class="mb-4 flex flex-wrap items-end gap-2">
        <div class="flex-1 min-w-[220px]">
          <label class="mb-1 block text-[12px] text-muted">Paket ara</label>
          <div class="flex gap-2">
            <input v-model="query" @keyup.enter="search" placeholder="örn. wireguard, samba, nano"
              class="flex-1 rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage" />
            <button @click="search" :disabled="busy" class="flex items-center gap-1.5 rounded-lg bg-acc px-3 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
              <Search class="h-4 w-4" /> Ara
            </button>
          </div>
        </div>
      </div>

      <div v-if="results.length" class="mb-4 max-h-64 overflow-auto rounded-lg border border-line">
        <div v-for="r in results" :key="r" class="flex items-center justify-between border-b border-[#f4f2ec] px-3 py-1.5 text-[12.5px] last:border-0">
          <span class="font-mono">{{ r }}</span>
          <button v-if="!installed.includes(r)" @click="install(r)" :disabled="busy" class="flex items-center gap-1 rounded-md bg-acc px-2 py-1 text-[11px] font-semibold text-off hover:opacity-95 disabled:opacity-60">
            <Download class="h-3 w-3" /> Kur
          </button>
          <span v-else class="text-[11px] text-sage">kurulu</span>
        </div>
      </div>

      <p v-if="msg" class="mb-3 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
    </Panel>

    <Panel :title="`Kurulu Paketler (${installed.length})`" icon-name="HardDrive">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="loadInstalled">
          <RefreshCw class="h-3.5 w-3.5" :class="loadingList ? 'animate-spin' : ''" /> Yenile
        </button>
      </template>
      <div class="max-h-[55vh] overflow-auto">
        <div v-for="p in installed" :key="p" class="flex items-center justify-between border-b border-[#f4f2ec] py-1.5 text-[12.5px] last:border-0">
          <span class="font-mono">{{ p }}</span>
          <button @click="remove(p)" :disabled="busy" class="rounded p-1 text-danger hover:bg-off disabled:opacity-60"><Trash2 class="h-4 w-4" /></button>
        </div>
        <p v-if="!installed.length && !loadingList" class="py-4 text-center text-[13px] text-muted">Liste boş.</p>
      </div>
    </Panel>
  </div>
</template>
