<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";

const ZONES = [
  { value: "Europe/Istanbul", tz: "<+03>-3" },
  { value: "UTC", tz: "UTC0" },
  { value: "Europe/London", tz: "GMT0BST,M3.5.0/1,M10.5.0" },
  { value: "Europe/Berlin", tz: "CET-1CEST,M3.5.0,M10.5.0/3" },
  { value: "America/New_York", tz: "EST5EDT,M3.2.0,M11.1.0" },
];

const sysName = ref("");
const ntpName = ref("");
const f = ref({ hostname: "", zonename: "UTC", ntp: false, servers: "" });
const orig = ref("{}");
const saving = ref(false);
const msg = ref("");
const err = ref(false);

const zoneOptions = computed(() => {
  const list = ZONES.map((z) => z.value);
  if (f.value.zonename && !list.includes(f.value.zonename)) list.unshift(f.value.zonename);
  return list;
});
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);

async function load() {
  const v = await uciGetAll("system");
  const sys = sectionsOfType(v, "system")[0] || {};
  sysName.value = sys[".name"] || "";
  const ntp = sectionsOfType(v, "timeserver")[0] || v.ntp || {};
  ntpName.value = ntp[".name"] || "ntp";
  const servers = ntp.server || [];
  f.value = {
    hostname: sys.hostname || "",
    zonename: sys.zonename || "UTC",
    ntp: ntp.enabled === "1" || ntp.enabled === 1,
    servers: (Array.isArray(servers) ? servers : [servers]).filter(Boolean).join("\n"),
  };
  orig.value = JSON.stringify(f.value);
}

async function save() {
  saving.value = true;
  msg.value = "";
  try {
    const tz = (ZONES.find((z) => z.value === f.value.zonename) || {}).tz || "UTC0";
    await uciSet("system", sysName.value, {
      hostname: f.value.hostname,
      zonename: f.value.zonename,
      timezone: tz,
    });
    await uciSet("system", ntpName.value, {
      enabled: f.value.ntp ? "1" : "0",
      server: f.value.servers.split("\n").map((s) => s.trim()).filter(Boolean),
    });
    await uciCommit("system");
    await exec("sh", ["-c", "/etc/init.d/system reload; /etc/init.d/sysntpd restart"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false;
    msg.value = "Kaydedildi.";
  } catch (e) {
    err.value = true;
    msg.value = "Hata: " + e.message;
  }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Saat & Sistem" icon-name="Settings">
      <FormRow label="Hostname"><TextInput v-model="f.hostname" /></FormRow>
      <FormRow label="Saat Dilimi">
        <SelectInput v-model="f.zonename" :options="zoneOptions" />
      </FormRow>
      <FormRow label="NTP ile saat eşitle"><Toggle v-model="f.ntp" /></FormRow>
      <FormRow label="NTP Sunucuları" hint="Her satıra bir sunucu">
        <textarea
          v-model="f.servers"
          rows="3"
          class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"
        ></textarea>
      </FormRow>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
  </div>
</template>
