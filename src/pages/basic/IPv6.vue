<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const MODE = [
  { value: "server", label: "Sunucu" },
  { value: "relay", label: "Aktarıcı (relay)" },
  { value: "hybrid", label: "Hibrit" },
  { value: "disabled", label: "Kapalı" },
];

const ula = ref("");
const globalsName = ref("globals");
const lanName = ref("lan");
const ra = ref("server");
const dhcpv6 = ref("server");
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ ula: ula.value, ra: ra.value, d: dhcpv6.value }) !== orig.value);

async function load() {
  try {
    const net = await uciGetAll("network");
    const g = sectionsOfType(net, "globals")[0] || {};
    globalsName.value = g[".name"] || "globals";
    ula.value = g.ula_prefix || "";
  } catch { /* yoksay */ }
  try {
    const dh = await uciGetAll("dhcp");
    const lan = dh.lan || sectionsOfType(dh, "dhcp")[0] || {};
    lanName.value = lan[".name"] || "lan";
    ra.value = lan.ra || "server";
    dhcpv6.value = lan.dhcpv6 || "server";
  } catch { /* yoksay */ }
  orig.value = JSON.stringify({ ula: ula.value, ra: ra.value, d: dhcpv6.value });
}

async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("network", globalsName.value, { ula_prefix: ula.value });
    await uciCommit("network");
    await uciSet("dhcp", lanName.value, { ra: ra.value, dhcpv6: dhcpv6.value });
    await uciCommit("dhcp");
    await exec("sh", ["-c", "/etc/init.d/network reload; /etc/init.d/odhcpd restart"]).catch(() => {});
    orig.value = JSON.stringify({ ula: ula.value, ra: ra.value, d: dhcpv6.value });
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="IPv6 Ayarları" icon-name="Globe">
      <FormRow label="ULA öneki" hint="örn. fdxx:xxxx:xxxx::/48"><TextInput v-model="ula" mono /></FormRow>
      <FormRow label="Router Advertisement (RA)"><SelectInput v-model="ra" :options="MODE" /></FormRow>
      <FormRow label="DHCPv6"><SelectInput v-model="dhcpv6" :options="MODE" /></FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
  </div>
</template>
