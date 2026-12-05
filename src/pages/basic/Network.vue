<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const PROTO = [
  { value: "static", label: "Statik IP" },
  { value: "dhcp", label: "DHCP istemci" },
  { value: "pppoe", label: "PPPoE" },
  { value: "none", label: "Yönetilmeyen" },
];

const ifaces = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(ifaces.value) !== orig.value);

async function load() {
  const v = await uciGetAll("network");
  ifaces.value = sectionsOfType(v, "interface")
    .filter((s) => s[".name"] !== "loopback")
    .map((s) => ({
      name: s[".name"],
      device: s.device || s.ifname || "",
      proto: s.proto || "none",
      ipaddr: s.ipaddr || "",
      netmask: s.netmask || "255.255.255.0",
      gateway: s.gateway || "",
      dns: Array.isArray(s.dns) ? s.dns.join(" ") : s.dns || "",
      username: s.username || "",
      password: s.password || "",
    }));
  orig.value = JSON.stringify(ifaces.value);
}

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const i of ifaces.value) {
      const vals = { proto: i.proto };
      if (i.proto === "static") {
        vals.ipaddr = i.ipaddr; vals.netmask = i.netmask;
        vals.gateway = i.gateway;
        vals.dns = i.dns.split(/\s+/).filter(Boolean);
      } else if (i.proto === "pppoe") {
        vals.username = i.username; vals.password = i.password;
      }
      await uciSet("network", i.name, vals);
    }
    await uciCommit("network");
    await exec("sh", ["-c", "/etc/init.d/network reload"]).catch(() => {});
    orig.value = JSON.stringify(ifaces.value);
    err.value = false; msg.value = "Kaydedildi, ağ yeniden yüklendi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel
      v-for="i in ifaces" :key="i.name"
      :title="`${i.name.toUpperCase()}${i.device ? ' — ' + i.device : ''}`"
      icon-name="Network"
    >
      <FormRow label="Protokol"><SelectInput v-model="i.proto" :options="PROTO" /></FormRow>
      <template v-if="i.proto === 'static'">
        <FormRow label="IP adresi"><TextInput v-model="i.ipaddr" /></FormRow>
        <FormRow label="Ağ maskesi"><TextInput v-model="i.netmask" /></FormRow>
        <FormRow label="Ağ geçidi"><TextInput v-model="i.gateway" /></FormRow>
        <FormRow label="DNS sunucuları" hint="Boşlukla ayrılmış"><TextInput v-model="i.dns" /></FormRow>
      </template>
      <template v-else-if="i.proto === 'pppoe'">
        <FormRow label="Kullanıcı adı"><TextInput v-model="i.username" /></FormRow>
        <FormRow label="Parola"><TextInput v-model="i.password" type="password" /></FormRow>
      </template>
    </Panel>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
