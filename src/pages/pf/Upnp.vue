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

const installed = ref(null);
const secName = ref("config");
const enabled = ref(false);
const secure = ref(true);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ e: enabled.value, s: secure.value }) !== orig.value);

async function detect() {
  installed.value = await checkInstalled({ config: "upnpd", bin: "miniupnpd" });
  if (installed.value) load();
}
async function load() {
  try {
    const v = await uciGetAll("upnpd");
    const s = sectionsOfType(v, "upnpd")[0] || {};
    secName.value = s[".name"] || "config";
    enabled.value = s.enabled === "1";
    secure.value = s.secure_mode !== "0";
    orig.value = JSON.stringify({ e: enabled.value, s: secure.value });
  } catch { /* yoksay */ }
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("upnpd", secName.value, { enabled: enabled.value ? "1" : "0", secure_mode: secure.value ? "1" : "0" });
    await uciCommit("upnpd");
    await exec("sh", ["-c", "/etc/init.d/miniupnpd restart"]).catch(() => {});
    orig.value = JSON.stringify({ e: enabled.value, s: secure.value });
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[760px] p-5">
    <PkgHint v-if="installed === false" pkg="miniupnpd" title="UPnP / NAT-PMP" @installed="detect" />
    <Panel v-else-if="installed" title="UPnP / NAT-PMP" icon-name="Shuffle">
      <FormRow label="UPnP etkin" hint="Uygulamaların port açmasına izin verir"><Toggle v-model="enabled" /></FormRow>
      <FormRow label="Güvenli mod" hint="Sadece istemcinin kendi IP'sine yönlendirme"><Toggle v-model="secure" /></FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
