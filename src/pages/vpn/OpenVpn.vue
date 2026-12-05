<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec, readFile, writeFile } from "../../lib/exec";
import { Trash2, Plus, Save, RefreshCw } from "lucide-vue-next";

const installed = ref(null);
const insts = ref([]);
const status = ref("");
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(insts.value.map((i) => ({ e: i.enabled, c: i.config }))) !== orig.value);

function b(v) { return v === "1" || v === 1; }
async function detect() {
  installed.value = await checkInstalled({ config: "openvpn", bin: "openvpn" });
  if (installed.value) { load(); loadStatus(); }
}
async function load() {
  const v = await uciGetAll("openvpn");
  insts.value = sectionsOfType(v, "openvpn").map((o) => ({
    section: o[".name"], name: o[".name"],
    enabled: b(o.enabled),
    config: o.config || "",
    fileText: "", fileLoaded: false, _del: false,
  }));
  for (const i of insts.value) if (i.config) {
    try { i.fileText = await readFile(i.config); i.fileLoaded = true; } catch { /* yoksay */ }
  }
  orig.value = JSON.stringify(insts.value.map((i) => ({ e: i.enabled, c: i.config })));
}
async function loadStatus() {
  try { const r = await exec("sh", ["-c", "logread -e openvpn 2>/dev/null | tail -20"]); status.value = r.stdout || ""; }
  catch { status.value = ""; }
}
function addInst() { insts.value.push({ section: null, name: "", enabled: true, config: "", fileText: "", fileLoaded: true, _new: true, _del: false }); }
async function svc(action) {
  try { await exec("sh", ["-c", `/etc/init.d/openvpn ${action}`]); msg.value = `${action} tamam.`; loadStatus(); }
  catch (e) { msg.value = "Hata: " + e.message; }
}
async function saveConfigFile(i) {
  if (!i.config) { msg.value = "Önce config dosya yolu girin."; return; }
  try { await writeFile(i.config, i.fileText ?? ""); msg.value = `${i.config} kaydedildi.`; }
  catch (e) { msg.value = "Hata: " + e.message; }
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const i of insts.value) {
      if (i._del && i.section) { await uciDelete("openvpn", i.section); continue; }
      if (i._del) continue;
      const vals = { enabled: i.enabled ? "1" : "0", config: i.config };
      if (i.section) await uciSet("openvpn", i.section, vals);
      else await uciAdd("openvpn", "openvpn", vals);
    }
    await uciCommit("openvpn");
    await exec("sh", ["-c", "/etc/init.d/openvpn restart"]).catch(() => {});
    await load(); await loadStatus();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="openvpn-openssl" title="OpenVPN" @installed="detect" />
    <template v-else-if="installed">
      <div class="mb-3 flex items-center justify-between">
        <p class="text-[12.5px] text-muted">Her örnek bir .ovpn/.conf dosyasına işaret eder; dosyayı aşağıda düzenleyebilirsiniz.</p>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addInst"><Plus class="h-3.5 w-3.5" /> Örnek Ekle</button>
      </div>

      <Panel v-for="(i, idx) in insts" :key="idx" :title="`OpenVPN — ${i.name || 'yeni'}`" icon-name="Lock">
        <template #actions>
          <button class="rounded p-1.5 text-danger hover:bg-off" @click="i._del = !i._del"><Trash2 class="h-4 w-4" /></button>
        </template>
        <FormRow v-if="i._new" label="Örnek adı"><TextInput v-model="i.name" /></FormRow>
        <FormRow label="Etkin"><Toggle v-model="i.enabled" /></FormRow>
        <FormRow label="Config dosyası yolu" hint="örn. /etc/openvpn/client.ovpn"><TextInput v-model="i.config" /></FormRow>
        <div v-if="i.config" class="mt-2">
          <div class="mb-1 flex items-center justify-between">
            <span class="text-[12px] text-muted">Config içeriği</span>
            <button @click="saveConfigFile(i)" class="flex items-center gap-1.5 rounded-md bg-acc px-2.5 py-1 text-[11px] font-semibold text-off hover:opacity-95"><Save class="h-3 w-3" /> Dosyayı Kaydet</button>
          </div>
          <textarea v-model="i.fileText" rows="10" spellcheck="false" class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[11.5px] leading-relaxed outline-none focus:border-sage"></textarea>
        </div>
      </Panel>
      <p v-if="!insts.length" class="text-[13px] text-muted">Tanımlı OpenVPN örneği yok. “Örnek Ekle” ile başlayın.</p>

      <Panel title="Durum / Günlük" icon-name="Activity">
        <template #actions>
          <div class="flex gap-1.5">
            <button @click="svc('restart')" class="rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off">Yeniden Başlat</button>
            <button @click="loadStatus" class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] hover:bg-off"><RefreshCw class="h-3.5 w-3.5" /></button>
          </div>
        </template>
        <pre class="max-h-[36vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ status || '—' }}</pre>
      </Panel>

      <div class="mx-auto max-w-[1120px]">
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </div>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
