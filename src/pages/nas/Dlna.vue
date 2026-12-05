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
import { exec } from "../../lib/exec";

const installed = ref(null);
const sec = ref("");
const f = ref({});
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);

function b(v, d = false) { return v === undefined ? d : v === "1" || v === 1; }
function lst(v) { return (Array.isArray(v) ? v : v ? [v] : []).join("\n"); }
async function detect() {
  installed.value = await checkInstalled({ config: "minidlna", bin: "minidlnad" });
  if (installed.value) load();
}
async function load() {
  const v = await uciGetAll("minidlna");
  const s = sectionsOfType(v, "minidlna")[0] || {};
  sec.value = s[".name"] || "config";
  f.value = {
    enabled: b(s.enabled),
    friendly_name: s.friendly_name || "OpenWrt DLNA",
    port: String(s.port ?? "8200"),
    interface: s.interface || "",
    media_dir: lst(s.media_dir),
    inotify: b(s.inotify, true),
    enable_tivo: b(s.enable_tivo),
    root_container: s.root_container || "",
  };
  orig.value = JSON.stringify(f.value);
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("minidlna", sec.value, {
      enabled: f.value.enabled ? "1" : "0",
      friendly_name: f.value.friendly_name, port: f.value.port, interface: f.value.interface,
      media_dir: f.value.media_dir.split("\n").map((x) => x.trim()).filter(Boolean),
      inotify: f.value.inotify ? "1" : "0",
      enable_tivo: f.value.enable_tivo ? "1" : "0",
      root_container: f.value.root_container,
    });
    await uciCommit("minidlna");
    await exec("sh", ["-c", f.value.enabled ? "/etc/init.d/minidlna enable; /etc/init.d/minidlna restart" : "/etc/init.d/minidlna stop; /etc/init.d/minidlna disable"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="minidlna" title="DLNA Medya Sunucusu" @installed="detect" />
    <Panel v-else-if="installed" title="DLNA Medya Sunucusu" icon-name="MonitorPlay">
      <FormRow label="Etkin"><Toggle v-model="f.enabled" /></FormRow>
      <FormRow label="Görünen ad"><TextInput v-model="f.friendly_name" /></FormRow>
      <FormRow label="Port"><TextInput v-model="f.port" /></FormRow>
      <FormRow label="Dinlenen arayüz" hint="Boş = tümü"><TextInput v-model="f.interface" /></FormRow>
      <FormRow label="Medya dizinleri" hint="Her satıra bir yol; önüne A,/V,/P, ekleyerek tip belirtebilirsiniz">
        <textarea v-model="f.media_dir" rows="3" class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
      </FormRow>
      <FormRow label="inotify (otomatik tarama)"><Toggle v-model="f.inotify" /></FormRow>
      <FormRow label="TiVo desteği"><Toggle v-model="f.enable_tivo" /></FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
