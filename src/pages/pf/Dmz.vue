<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { TriangleAlert } from "lucide-vue-next";

const DMZ = "hx21_dmz";
const enabled = ref(false);
const ip = ref("");
const sectionName = ref(null);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ e: enabled.value, i: ip.value }) !== orig.value);

async function load() {
  const v = await uciGetAll("firewall");
  const r = sectionsOfType(v, "redirect").find((x) => x.name === DMZ);
  if (r) { sectionName.value = r[".name"]; enabled.value = r.enabled !== "0"; ip.value = r.dest_ip || ""; }
  else { sectionName.value = null; enabled.value = false; ip.value = ""; }
  orig.value = JSON.stringify({ e: enabled.value, i: ip.value });
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    if (!enabled.value && sectionName.value) {
      await uciDelete("firewall", sectionName.value);
    } else if (enabled.value) {
      const vals = { name: DMZ, target: "DNAT", src: "wan", dest: "lan", proto: "all", dest_ip: ip.value, enabled: "1" };
      if (sectionName.value) await uciSet("firewall", sectionName.value, vals);
      else await uciAdd("firewall", "redirect", vals);
    }
    await uciCommit("firewall");
    await exec("sh", ["-c", "/etc/init.d/firewall reload"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[760px] p-5">
    <Panel title="DMZ (Demilitarized Zone)" icon-name="ShieldAlert">
      <div class="mb-3 flex items-start gap-2 rounded-lg bg-[#fbf1ec] px-3 py-2.5 text-[12.5px] text-danger">
        <TriangleAlert class="mt-0.5 h-4 w-4 flex-none" />
        DMZ, WAN'dan gelen tüm trafiği tek bir dahili cihaza yönlendirir. Güvenlik riski oluşturabilir.
      </div>
      <FormRow label="DMZ etkin"><Toggle v-model="enabled" /></FormRow>
      <FormRow v-if="enabled" label="Hedef cihaz IP"><TextInput v-model="ip" placeholder="192.168.1.x" /></FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
  </div>
</template>
