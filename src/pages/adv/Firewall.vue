<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const POL = ["ACCEPT", "REJECT", "DROP"];
const defName = ref("");
const f = ref({ input: "ACCEPT", output: "ACCEPT", forward: "REJECT", syn: true });
const zones = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);

async function load() {
  const v = await uciGetAll("firewall");
  const d = sectionsOfType(v, "defaults")[0] || {};
  defName.value = d[".name"] || "";
  f.value = {
    input: d.input || "ACCEPT",
    output: d.output || "ACCEPT",
    forward: d.forward || "REJECT",
    syn: d.synflood_protect !== "0",
  };
  zones.value = sectionsOfType(v, "zone").map((z) => ({
    name: z.name || z[".name"],
    input: z.input || "ACCEPT", output: z.output || "ACCEPT", forward: z.forward || "REJECT",
    masq: z.masq === "1",
  }));
  orig.value = JSON.stringify(f.value);
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("firewall", defName.value, {
      input: f.value.input, output: f.value.output, forward: f.value.forward,
      synflood_protect: f.value.syn ? "1" : "0",
    });
    await uciCommit("firewall");
    await exec("sh", ["-c", "/etc/init.d/firewall reload"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Varsayılan Politikalar" icon-name="Shield">
      <FormRow label="Gelen (Input)"><SelectInput v-model="f.input" :options="POL" /></FormRow>
      <FormRow label="Giden (Output)"><SelectInput v-model="f.output" :options="POL" /></FormRow>
      <FormRow label="İletilen (Forward)"><SelectInput v-model="f.forward" :options="POL" /></FormRow>
      <FormRow label="SYN-flood koruması"><Toggle v-model="f.syn" /></FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>

    <Panel title="Bölgeler (Zones)" icon-name="Layers">
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Bölge</th><th class="py-2 pr-3 font-semibold">Gelen</th>
            <th class="py-2 pr-3 font-semibold">Giden</th><th class="py-2 pr-3 font-semibold">İletilen</th>
            <th class="py-2 font-semibold">Masq (NAT)</th>
          </tr></thead>
          <tbody>
            <tr v-for="z in zones" :key="z.name" class="border-b border-[#f4f2ec]">
              <td class="py-2 pr-3 font-semibold">{{ z.name }}</td>
              <td class="py-2 pr-3">{{ z.input }}</td><td class="py-2 pr-3">{{ z.output }}</td>
              <td class="py-2 pr-3">{{ z.forward }}</td>
              <td class="py-2">{{ z.masq ? "✓" : "—" }}</td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="mt-2 text-[12px] text-muted">Bölge ve kural detayları için Araçlar › Komut üzerinden <code class="font-mono">uci</code> kullanılabilir.</p>
    </Panel>
  </div>
</template>
