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

const ENC = [
  { value: "none", label: "Açık (şifresiz)" },
  { value: "psk2", label: "WPA2-PSK" },
  { value: "psk-mixed", label: "WPA/WPA2-PSK" },
  { value: "sae", label: "WPA3-SAE" },
  { value: "sae-mixed", label: "WPA2/WPA3" },
];

const radios = ref([]); // {name, band, channel}
const ifaces = ref([]); // {name, device, ssid, encryption, key, disabled}
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);

const dirty = computed(() => JSON.stringify({ r: radios.value, i: ifaces.value }) !== orig.value);

async function load() {
  const v = await uciGetAll("wireless");
  radios.value = sectionsOfType(v, "wifi-device").map((d) => ({
    name: d[".name"],
    band: d.band === "5g" || d.hwmode === "11a" ? "5 GHz" : "2.4 GHz",
    channel: String(d.channel || "auto"),
  }));
  ifaces.value = sectionsOfType(v, "wifi-iface")
    .filter((i) => (i.mode || "ap") === "ap")
    .map((i) => ({
      name: i[".name"],
      device: i.device,
      ssid: i.ssid || "",
      encryption: i.encryption || "none",
      key: i.key || "",
      disabled: i.disabled === "1",
    }));
  orig.value = JSON.stringify({ r: radios.value, i: ifaces.value });
}

function radioBand(dev) {
  const r = radios.value.find((x) => x.name === dev);
  return r ? r.band : "";
}

async function save() {
  saving.value = true;
  msg.value = "";
  try {
    for (const r of radios.value)
      await uciSet("wireless", r.name, { channel: r.channel });
    for (const i of ifaces.value)
      await uciSet("wireless", i.name, {
        ssid: i.ssid,
        encryption: i.encryption,
        key: i.encryption === "none" ? "" : i.key,
        disabled: i.disabled ? "1" : "0",
      });
    await uciCommit("wireless");
    await exec("sh", ["-c", "wifi reload"]).catch(() => {});
    orig.value = JSON.stringify({ r: radios.value, i: ifaces.value });
    err.value = false;
    msg.value = "Kaydedildi. Kablosuz yeniden yüklendi.";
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
    <Panel
      v-for="i in ifaces"
      :key="i.name"
      :title="`Kablosuz Ağ — ${radioBand(i.device)} (${i.device})`"
      icon-name="Wifi"
    >
      <FormRow label="Etkin"><Toggle :model-value="!i.disabled" @update:model-value="(v) => (i.disabled = !v)" /></FormRow>
      <FormRow label="SSID (ağ adı)"><TextInput v-model="i.ssid" /></FormRow>
      <FormRow label="Güvenlik"><SelectInput v-model="i.encryption" :options="ENC" /></FormRow>
      <FormRow v-if="i.encryption !== 'none'" label="Parola" hint="En az 8 karakter">
        <TextInput v-model="i.key" type="text" />
      </FormRow>
      <FormRow label="Kanal">
        <SelectInput
          v-model="radios.find((r) => r.name === i.device).channel"
          :options="['auto', '1', '6', '11', '36', '40', '44', '48', '149', '153', '157', '161']"
        />
      </FormRow>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
    <p v-if="!ifaces.length" class="text-[13px] text-muted">Kablosuz arayüz bulunamadı.</p>
  </div>
</template>
