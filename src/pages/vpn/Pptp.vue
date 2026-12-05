<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import PkgHint from "../../components/PkgHint.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec, readFile, writeFile } from "../../lib/exec";
import { Save } from "lucide-vue-next";

const installed = ref(null);
const sec = ref("");
const f = ref({ enabled: false, localip: "", remoteip: "" });
const chap = ref("");
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);

function b(v) { return v === "1" || v === 1; }
async function detect() {
  installed.value = await checkInstalled({ config: "pptpd", bin: "pptpd" });
  if (installed.value) load();
}
async function load() {
  const v = await uciGetAll("pptpd");
  const s = sectionsOfType(v, "pptpd")[0] || {};
  sec.value = s[".name"] || "pptpd";
  f.value = { enabled: b(s.enabled), localip: s.localip || "192.168.0.1", remoteip: s.remoteip || "192.168.0.20-30" };
  try { chap.value = await readFile("/etc/ppp/chap-secrets"); } catch { chap.value = "# kullanıcı  *  parola  *\n"; }
  orig.value = JSON.stringify(f.value);
}
async function saveChap() {
  try { await writeFile("/etc/ppp/chap-secrets", chap.value); msg.value = "Kullanıcılar kaydedildi."; }
  catch (e) { msg.value = "Hata: " + e.message; }
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("pptpd", sec.value, { enabled: f.value.enabled ? "1" : "0", localip: f.value.localip, remoteip: f.value.remoteip });
    await uciCommit("pptpd");
    await exec("sh", ["-c", f.value.enabled ? "/etc/init.d/pptpd enable; /etc/init.d/pptpd restart" : "/etc/init.d/pptpd stop; /etc/init.d/pptpd disable"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="pptpd" title="PPTP Sunucusu" @installed="detect" />
    <template v-else-if="installed">
      <Panel title="PPTP Sunucusu" icon-name="Lock">
        <FormRow label="Etkin"><Toggle v-model="f.enabled" /></FormRow>
        <FormRow label="Yerel IP" hint="Sunucu adresi"><TextInput v-model="f.localip" /></FormRow>
        <FormRow label="İstemci IP aralığı" hint="örn. 192.168.0.20-30"><TextInput v-model="f.remoteip" /></FormRow>
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </Panel>
      <Panel title="Kullanıcılar (chap-secrets)" icon-name="KeyRound">
        <template #actions>
          <button @click="saveChap" class="flex items-center gap-1.5 rounded-md bg-acc px-3 py-1 text-[11.5px] font-semibold text-off hover:opacity-95"><Save class="h-3.5 w-3.5" /> Kaydet</button>
        </template>
        <p class="mb-1 text-[12px] text-muted">Biçim: <code class="font-mono">kullanıcı * parola *</code> (her satıra bir kullanıcı)</p>
        <textarea v-model="chap" rows="8" spellcheck="false" class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12px] leading-relaxed outline-none focus:border-sage"></textarea>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
