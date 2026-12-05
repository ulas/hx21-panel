<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const FILTER = [
  { value: "disable", label: "Kapalı" },
  { value: "allow", label: "Yalnızca listedekiler (beyaz liste)" },
  { value: "deny", label: "Listedekiler hariç (kara liste)" },
];
const ifaces = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(ifaces.value) !== orig.value);

async function load() {
  const v = await uciGetAll("wireless");
  ifaces.value = sectionsOfType(v, "wifi-iface")
    .filter((i) => (i.mode || "ap") === "ap")
    .map((i) => ({
      name: i[".name"], ssid: i.ssid || i[".name"],
      macfilter: i.macfilter || "disable",
      maclist: (Array.isArray(i.maclist) ? i.maclist : i.maclist ? [i.maclist] : []).join("\n"),
    }));
  orig.value = JSON.stringify(ifaces.value);
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const i of ifaces.value) {
      await uciSet("wireless", i.name, {
        macfilter: i.macfilter,
        maclist: i.maclist.split("\n").map((s) => s.trim()).filter(Boolean),
      });
    }
    await uciCommit("wireless");
    await exec("sh", ["-c", "wifi reload"]).catch(() => {});
    orig.value = JSON.stringify(ifaces.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel v-for="i in ifaces" :key="i.name" :title="`MAC Filtresi — ${i.ssid}`" icon-name="ShieldBan">
      <FormRow label="Filtre modu"><SelectInput v-model="i.macfilter" :options="FILTER" /></FormRow>
      <FormRow v-if="i.macfilter !== 'disable'" label="MAC listesi" hint="Her satıra bir MAC">
        <textarea v-model="i.maclist" rows="4"
          class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
      </FormRow>
    </Panel>
    <p v-if="!ifaces.length" class="text-[13px] text-muted">Kablosuz arayüz bulunamadı.</p>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
