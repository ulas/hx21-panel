<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const secName = ref("");
const f = ref({ domain: "lan", local: "/lan/", rebind: true, dnssec: false, noresolv: false, cachesize: "150" });
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);

async function load() {
  const v = await uciGetAll("dhcp");
  const d = sectionsOfType(v, "dnsmasq")[0] || {};
  secName.value = d[".name"] || "";
  f.value = {
    domain: d.domain || "lan",
    local: d.local || "/lan/",
    rebind: d.rebind_protection !== "0",
    dnssec: d.dnssec === "1",
    noresolv: d.noresolv === "1",
    cachesize: String(d.cachesize || "150"),
  };
  orig.value = JSON.stringify(f.value);
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("dhcp", secName.value, {
      domain: f.value.domain, local: f.value.local,
      rebind_protection: f.value.rebind ? "1" : "0",
      dnssec: f.value.dnssec ? "1" : "0",
      noresolv: f.value.noresolv ? "1" : "0",
      cachesize: f.value.cachesize,
    });
    await uciCommit("dhcp");
    await exec("sh", ["-c", "/etc/init.d/dnsmasq restart"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="DHCP / DNS (dnsmasq)" icon-name="Server">
      <FormRow label="Yerel alan adı"><TextInput v-model="f.domain" /></FormRow>
      <FormRow label="Local" hint="örn. /lan/"><TextInput v-model="f.local" /></FormRow>
      <FormRow label="DNS önbellek boyutu"><TextInput v-model="f.cachesize" /></FormRow>
      <FormRow label="DNS rebind koruması"><Toggle v-model="f.rebind" /></FormRow>
      <FormRow label="DNSSEC"><Toggle v-model="f.dnssec" /></FormRow>
      <FormRow label="Yalnızca tanımlı upstream (noresolv)" hint="/etc/resolv.conf yok sayılır"><Toggle v-model="f.noresolv" /></FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
  </div>
</template>
