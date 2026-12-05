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
import { Wifi, Radio } from "lucide-vue-next";

const HTMODE = ["HT20", "HT40", "VHT20", "VHT40", "VHT80", "VHT160", "HE20", "HE40", "HE80", "HE160", "EHT80", "EHT160", "EHT320", "NOHT"];
const MODE = [
  { value: "ap", label: "Erişim Noktası (AP)" },
  { value: "sta", label: "İstemci (Client)" },
  { value: "adhoc", label: "Ad-Hoc" },
  { value: "monitor", label: "Monitor" },
];
const ENC = [
  { value: "none", label: "Açık (şifresiz)" },
  { value: "owe", label: "OWE (Geliştirilmiş Açık)" },
  { value: "psk", label: "WPA-PSK" },
  { value: "psk2", label: "WPA2-PSK" },
  { value: "psk-mixed", label: "WPA/WPA2-PSK (karma)" },
  { value: "sae", label: "WPA3-SAE" },
  { value: "sae-mixed", label: "WPA2/WPA3 (karma)" },
  { value: "wpa2", label: "WPA2-EAP (Enterprise)" },
  { value: "wpa3", label: "WPA3-EAP (Enterprise)" },
];
const MFP = [
  { value: "0", label: "Devre dışı" },
  { value: "1", label: "İsteğe bağlı" },
  { value: "2", label: "Zorunlu" },
];
const CIPHER = [
  { value: "auto", label: "Otomatik" },
  { value: "ccmp", label: "CCMP (AES)" },
  { value: "tkip", label: "TKIP" },
  { value: "tkip+ccmp", label: "TKIP + CCMP" },
];
const CHANNELS_24 = ["auto", "1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13"];
const CHANNELS_5 = ["auto", "36", "40", "44", "48", "52", "56", "60", "64", "100", "104", "108", "112", "116", "120", "124", "128", "132", "136", "140", "149", "153", "157", "161", "165"];

const radios = ref([]);
const ifaces = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ r: radios.value, i: ifaces.value }) !== orig.value);

function b(v) { return v === "1" || v === 1; }
function isEap(e) { return e === "wpa" || e === "wpa2" || e === "wpa3"; }
function isOpen(e) { return e === "none" || e === "owe"; }

function radioBand(d) {
  if (d.band === "5g" || d.hwmode === "11a") return "5 GHz";
  if (d.band === "6g") return "6 GHz";
  return "2.4 GHz";
}

async function load() {
  const v = await uciGetAll("wireless");
  radios.value = sectionsOfType(v, "wifi-device").map((d) => ({
    name: d[".name"],
    band: radioBand(d),
    disabled: b(d.disabled),
    channel: String(d.channel ?? "auto"),
    htmode: d.htmode || "HT20",
    country: d.country || "",
    txpower: String(d.txpower ?? ""),
    cell_density: String(d.cell_density ?? ""),
  }));
  ifaces.value = sectionsOfType(v, "wifi-iface").map((i) => ({
    name: i[".name"],
    device: i.device,
    disabled: b(i.disabled),
    mode: i.mode || "ap",
    ssid: i.ssid || "",
    network: Array.isArray(i.network) ? i.network.join(" ") : i.network || "lan",
    hidden: b(i.hidden),
    wmm: i.wmm === undefined ? true : b(i.wmm),
    isolate: b(i.isolate),
    maxassoc: String(i.maxassoc ?? ""),
    encryption: i.encryption || "none",
    key: i.key || "",
    cipher: i.cipher || "auto",
    ieee80211w: String(i.ieee80211w ?? "0"),
    ieee80211r: b(i.ieee80211r),
    mobility_domain: i.mobility_domain || "",
    dtim_period: String(i.dtim_period ?? ""),
    auth_server: i.auth_server || "",
    auth_port: String(i.auth_port ?? "1812"),
    auth_secret: i.auth_secret || "",
    _adv: false,
  }));
  orig.value = JSON.stringify({ r: radios.value, i: ifaces.value });
}

function channelsFor(dev) {
  const r = radios.value.find((x) => x.name === dev);
  return r && r.band.startsWith("5") ? CHANNELS_5 : CHANNELS_24;
}
function ifacesOf(dev) { return ifaces.value.filter((i) => i.device === dev); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const r of radios.value) {
      await uciSet("wireless", r.name, {
        disabled: r.disabled ? "1" : "0",
        channel: r.channel,
        htmode: r.htmode,
        country: r.country,
        txpower: r.txpower,
        cell_density: r.cell_density,
      });
    }
    for (const i of ifaces.value) {
      const vals = {
        device: i.device, mode: i.mode, ssid: i.ssid,
        network: i.network.split(/\s+/).filter(Boolean),
        disabled: i.disabled ? "1" : "0",
        hidden: i.hidden ? "1" : "0",
        wmm: i.wmm ? "1" : "0",
        isolate: i.isolate ? "1" : "0",
        maxassoc: i.maxassoc,
        encryption: i.encryption,
        key: isOpen(i.encryption) ? "" : i.key,
        cipher: i.cipher,
        ieee80211w: i.ieee80211w,
        ieee80211r: i.ieee80211r ? "1" : "0",
        mobility_domain: i.mobility_domain,
        dtim_period: i.dtim_period,
      };
      if (isEap(i.encryption)) {
        Object.assign(vals, { auth_server: i.auth_server, auth_port: i.auth_port, auth_secret: i.auth_secret });
      }
      await uciSet("wireless", i.name, vals);
    }
    await uciCommit("wireless");
    await exec("sh", ["-c", "wifi reload"]).catch(() => {});
    orig.value = JSON.stringify({ r: radios.value, i: ifaces.value });
    err.value = false; msg.value = "Kaydedildi, kablosuz yeniden yüklendi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <template v-for="r in radios" :key="r.name">
      <!-- Radyo (wifi-device) -->
      <Panel :title="`Radyo — ${r.band} (${r.name})`" icon-name="Radio">
        <FormRow label="Etkin"><Toggle :model-value="!r.disabled" @update:model-value="(v) => (r.disabled = !v)" /></FormRow>
        <FormRow label="Kanal"><SelectInput v-model="r.channel" :options="channelsFor(r.name)" /></FormRow>
        <FormRow label="Kanal genişliği (htmode)"><SelectInput v-model="r.htmode" :options="HTMODE" /></FormRow>
        <FormRow label="Ülke kodu" hint="İki harf, örn. TR"><TextInput v-model="r.country" /></FormRow>
        <FormRow label="İletim gücü (dBm)" hint="Boş = azami"><TextInput v-model="r.txpower" /></FormRow>
        <FormRow label="Hücre yoğunluğu" hint="0=kapalı · uzak istemciler için"><TextInput v-model="r.cell_density" /></FormRow>
      </Panel>

      <!-- Bu radyonun arayüzleri (wifi-iface) -->
      <Panel
        v-for="i in ifacesOf(r.name)" :key="i.name"
        :title="`Ağ — ${i.ssid || i.name} (${r.band})`" icon-name="Wifi"
      >
        <FormRow label="Etkin"><Toggle :model-value="!i.disabled" @update:model-value="(v) => (i.disabled = !v)" /></FormRow>
        <FormRow label="Mod"><SelectInput v-model="i.mode" :options="MODE" /></FormRow>
        <FormRow label="SSID (ağ adı)"><TextInput v-model="i.ssid" /></FormRow>
        <FormRow label="Ağ (network)" hint="Köprülenecek arayüz, örn. lan"><TextInput v-model="i.network" /></FormRow>
        <FormRow label="SSID'yi gizle"><Toggle v-model="i.hidden" /></FormRow>
        <FormRow label="WMM (Wi-Fi Multimedia)"><Toggle v-model="i.wmm" /></FormRow>

        <!-- Güvenlik -->
        <FormRow label="Şifreleme"><SelectInput v-model="i.encryption" :options="ENC" /></FormRow>
        <FormRow v-if="!isOpen(i.encryption) && !isEap(i.encryption)" label="Parola" hint="En az 8 karakter">
          <TextInput v-model="i.key" type="text" />
        </FormRow>
        <template v-if="isEap(i.encryption)">
          <FormRow label="RADIUS sunucusu"><TextInput v-model="i.auth_server" /></FormRow>
          <FormRow label="RADIUS portu"><TextInput v-model="i.auth_port" /></FormRow>
          <FormRow label="RADIUS parolası"><TextInput v-model="i.auth_secret" type="password" /></FormRow>
        </template>

        <!-- Gelişmiş -->
        <FormRow label="Gelişmiş ayarlar"><Toggle v-model="i._adv" /></FormRow>
        <template v-if="i._adv">
          <FormRow v-if="!isOpen(i.encryption)" label="Şifre birimi (cipher)"><SelectInput v-model="i.cipher" :options="CIPHER" /></FormRow>
          <FormRow label="802.11w (MFP)" hint="Yönetim çerçevesi koruması"><SelectInput v-model="i.ieee80211w" :options="MFP" /></FormRow>
          <FormRow label="802.11r (Hızlı Geçiş)"><Toggle v-model="i.ieee80211r" /></FormRow>
          <FormRow v-if="i.ieee80211r" label="Mobility Domain" hint="4 haneli hex, örn. 4f57"><TextInput v-model="i.mobility_domain" /></FormRow>
          <FormRow label="İstemci izolasyonu"><Toggle v-model="i.isolate" /></FormRow>
          <FormRow label="Maksimum istemci" hint="0/boş = sınırsız"><TextInput v-model="i.maxassoc" /></FormRow>
          <FormRow label="DTIM aralığı"><TextInput v-model="i.dtim_period" /></FormRow>
        </template>
      </Panel>
    </template>

    <p v-if="!radios.length" class="text-[13px] text-muted">Kablosuz radyo bulunamadı.</p>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
