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
const queues = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(queues.value) !== orig.value);

async function detect() {
  installed.value = await checkInstalled({ config: "sqm", bin: "tc" });
  if (installed.value) load();
}
async function load() {
  try {
    const v = await uciGetAll("sqm");
    queues.value = sectionsOfType(v, "queue").map((q) => ({
      name: q[".name"], iface: q.interface || "", enabled: q.enabled === "1",
      down: String(q.download || "0"), up: String(q.upload || "0"),
    }));
    orig.value = JSON.stringify(queues.value);
  } catch { queues.value = []; }
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const q of queues.value) {
      await uciSet("sqm", q.name, {
        interface: q.iface, enabled: q.enabled ? "1" : "0",
        download: q.down, upload: q.up,
      });
    }
    await uciCommit("sqm");
    await exec("sh", ["-c", "/etc/init.d/sqm restart"]).catch(() => {});
    orig.value = JSON.stringify(queues.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="sqm-scripts" title="QoS / Akıllı Kuyruk (SQM)" @installed="detect" />
    <template v-else-if="installed">
      <Panel v-for="q in queues" :key="q.name" :title="`SQM — ${q.iface || q.name}`" icon-name="Gauge">
        <FormRow label="Etkin"><Toggle v-model="q.enabled" /></FormRow>
        <FormRow label="Arayüz" hint="örn. wan, eth1"><TextInput v-model="q.iface" /></FormRow>
        <FormRow label="İndirme (kbit/s)" hint="0 = sınırsız"><TextInput v-model="q.down" /></FormRow>
        <FormRow label="Yükleme (kbit/s)" hint="0 = sınırsız"><TextInput v-model="q.up" /></FormRow>
      </Panel>
      <p v-if="!queues.length" class="text-[13px] text-muted">Tanımlı SQM kuyruğu yok. Araçlar › Komut ile <code class="font-mono">uci</code> üzerinden ekleyebilirsiniz.</p>
      <div class="mx-auto max-w-[1120px]">
        <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
      </div>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
