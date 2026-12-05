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
const CONLOG = [
  { value: "8", label: "8 — Debug" }, { value: "7", label: "7 — Info" },
  { value: "6", label: "6 — Notice" }, { value: "5", label: "5 — Warning" },
  { value: "4", label: "4 — Error" }, { value: "3", label: "3 — Critical" },
];
const LOGPROTO = ["udp", "tcp"];

const sec = ref("");
const f = ref({});
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(f.value) !== orig.value);
const zoneOptions = computed(() => {
  const list = ZONES.map((z) => z.value);
  if (f.value.zonename && !list.includes(f.value.zonename)) list.unshift(f.value.zonename);
  return list;
});

function b(v) { return v === "1" || v === 1; }
async function load() {
  const v = await uciGetAll("system");
  const s = sectionsOfType(v, "system")[0] || {};
  sec.value = s[".name"] || "";
  f.value = {
    hostname: s.hostname || "",
    zonename: s.zonename || "UTC",
    description: s.description || "",
    notes: s.notes || "",
    conloglevel: String(s.conloglevel ?? "7"),
    cronloglevel: String(s.cronloglevel ?? "5"),
    log_size: String(s.log_size ?? "64"),
    log_ip: s.log_ip || "",
    log_port: String(s.log_port ?? "514"),
    log_proto: s.log_proto || "udp",
    log_file: s.log_file || "",
    ttylogin: b(s.ttylogin),
    zram_size_mb: String(s.zram_size_mb ?? ""),
    zram_comp_algo: s.zram_comp_algo || "",
  };
  orig.value = JSON.stringify(f.value);
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    const tz = (ZONES.find((z) => z.value === f.value.zonename) || {}).tz || "UTC0";
    await uciSet("system", sec.value, {
      hostname: f.value.hostname, zonename: f.value.zonename, timezone: tz,
      description: f.value.description, notes: f.value.notes,
      conloglevel: f.value.conloglevel, cronloglevel: f.value.cronloglevel,
      log_size: f.value.log_size, log_ip: f.value.log_ip, log_port: f.value.log_port,
      log_proto: f.value.log_proto, log_file: f.value.log_file,
      ttylogin: f.value.ttylogin ? "1" : "0",
      zram_size_mb: f.value.zram_size_mb, zram_comp_algo: f.value.zram_comp_algo,
    });
    await uciCommit("system");
    await exec("sh", ["-c", "/etc/init.d/system reload; /etc/init.d/log restart; uci get system.@system[0].hostname | xargs -r -I{} sh -c 'echo {} > /proc/sys/kernel/hostname'"]).catch(() => {});
    orig.value = JSON.stringify(f.value);
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Genel Sistem" icon-name="Settings">
      <FormRow label="Hostname"><TextInput v-model="f.hostname" /></FormRow>
      <FormRow label="Saat dilimi"><SelectInput v-model="f.zonename" :options="zoneOptions" /></FormRow>
      <FormRow label="Açıklama" hint="İsteğe bağlı cihaz açıklaması"><TextInput v-model="f.description" /></FormRow>
      <FormRow label="Notlar"><TextInput v-model="f.notes" /></FormRow>
    </Panel>

    <Panel title="Günlükleme (Logging)" icon-name="ScrollText">
      <FormRow label="Tampon boyutu (KiB)"><TextInput v-model="f.log_size" /></FormRow>
      <FormRow label="Uzak günlük sunucusu IP" hint="Boş = kapalı"><TextInput v-model="f.log_ip" /></FormRow>
      <FormRow label="Uzak günlük portu"><TextInput v-model="f.log_port" /></FormRow>
      <FormRow label="Uzak günlük protokolü"><SelectInput v-model="f.log_proto" :options="LOGPROTO" /></FormRow>
      <FormRow label="Günlük dosyası yolu" hint="Boş = yalnız bellek"><TextInput v-model="f.log_file" /></FormRow>
      <FormRow label="Konsol günlük seviyesi"><SelectInput v-model="f.conloglevel" :options="CONLOG" /></FormRow>
      <FormRow label="Cron günlük seviyesi"><SelectInput v-model="f.cronloglevel" :options="CONLOG" /></FormRow>
    </Panel>

    <Panel title="Dil ve Gelişmiş" icon-name="Cpu">
      <FormRow label="Seri konsol girişi (ttylogin)"><Toggle v-model="f.ttylogin" /></FormRow>
      <FormRow label="zram boyutu (MB)" hint="Sıkıştırılmış RAM takası; boş = varsayılan"><TextInput v-model="f.zram_size_mb" /></FormRow>
      <FormRow label="zram sıkıştırma algoritması" hint="örn. lzo, zstd"><TextInput v-model="f.zram_comp_algo" /></FormRow>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
