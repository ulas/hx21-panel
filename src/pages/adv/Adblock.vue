<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import FormRow from "../../components/form/FormRow.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { RefreshCw } from "lucide-vue-next";

const installed = ref(null);
const secName = ref("global");
const enabled = ref(false);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const status = ref("");
const dirty = computed(() => String(enabled.value) !== orig.value);

async function detect() {
  installed.value = await checkInstalled({ config: "adblock", bin: "adblock" });
  if (installed.value) { load(); loadStatus(); }
}
async function load() {
  try {
    const v = await uciGetAll("adblock");
    const g = sectionsOfType(v, "adblock")[0] || v.global || {};
    secName.value = g[".name"] || "global";
    enabled.value = g.adb_enabled === "1" || g.enabled === "1";
    orig.value = String(enabled.value);
  } catch { /* yoksay */ }
}
async function loadStatus() {
  try {
    const r = await exec("sh", ["-c", "/etc/init.d/adblock status 2>/dev/null | head -n 30"]);
    status.value = r.stdout || "";
  } catch { /* yoksay */ }
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("adblock", secName.value, { adb_enabled: enabled.value ? "1" : "0" });
    await uciCommit("adblock");
    await exec("sh", ["-c", enabled.value ? "/etc/init.d/adblock reload" : "/etc/init.d/adblock stop"]).catch(() => {});
    orig.value = String(enabled.value);
    err.value = false; msg.value = "Kaydedildi."; loadStatus();
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="adblock" title="Reklam Engelleme (Adblock)" @installed="detect" />
    <template v-else-if="installed">
      <Panel title="Adblock" icon-name="ShieldBan">
        <FormRow label="Reklam engelleme etkin"><Toggle v-model="enabled" /></FormRow>
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </Panel>
      <Panel title="Durum" icon-name="Activity">
        <template #actions>
          <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="loadStatus">
            <RefreshCw class="h-3.5 w-3.5" /> Yenile
          </button>
        </template>
        <pre class="max-h-[50vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off">{{ status || "—" }}</pre>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
