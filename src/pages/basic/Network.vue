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

const PROTO = [
  { value: "static", label: "Statik adres" },
  { value: "dhcp", label: "DHCP istemci" },
  { value: "dhcpv6", label: "DHCPv6 istemci" },
  { value: "pppoe", label: "PPPoE" },
  { value: "none", label: "Yönetilmeyen" },
];

const ifaces = ref([]);
const zones = ref([]); // {name, networks:[]}
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ i: ifaces.value, z: zoneMap.value }) !== orig.value);

const zoneMap = computed(() => ifaces.value.map((i) => i.zone));
const zoneOptions = computed(() => [
  { value: "", label: "— (bölge yok) —" },
  ...zones.value.map((z) => ({ value: z.name, label: z.name })),
]);

function b(v) { return v === "1" || v === 1; }
function asList(v) { return Array.isArray(v) ? v : v ? [v] : []; }

async function load() {
  const net = await uciGetAll("network");
  // firewall bölgeleri
  try {
    const fw = await uciGetAll("firewall");
    zones.value = sectionsOfType(fw, "zone").map((z) => ({
      section: z[".name"], name: z.name || z[".name"], networks: asList(z.network),
    }));
  } catch { zones.value = []; }

  ifaces.value = sectionsOfType(net, "interface")
    .filter((s) => s[".name"] !== "loopback")
    .map((s) => {
      const name = s[".name"];
      const z = zones.value.find((zz) => zz.networks.includes(name));
      return {
        name,
        proto: s.proto || "none",
        device: s.device || s.ifname || "",
        // static
        ipaddr: s.ipaddr || "", netmask: s.netmask || "255.255.255.0",
        gateway: s.gateway || "", broadcast: s.broadcast || "",
        dns: asList(s.dns).join(" "),
        ip6addr: s.ip6addr || "", ip6gw: s.ip6gw || "", ip6assign: String(s.ip6assign ?? ""),
        // dhcp
        hostname: s.hostname || "",
        // pppoe
        username: s.username || "", password: s.password || "",
        ac: s.ac || "", service: s.service || "",
        // gelişmiş
        auto: s.auto === undefined ? true : b(s.auto),
        defaultroute: s.defaultroute === undefined ? true : b(s.defaultroute),
        peerdns: s.peerdns === undefined ? true : b(s.peerdns),
        metric: String(s.metric ?? ""),
        macaddr: s.macaddr || "",
        mtu: String(s.mtu ?? ""),
        delegate: s.delegate === undefined ? true : b(s.delegate),
        force_link: b(s.force_link),
        _adv: false,
        zone: z ? z.name : "",
      };
    });
  orig.value = JSON.stringify({ i: ifaces.value, z: ifaces.value.map((i) => i.zone) });
}

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const i of ifaces.value) {
      const vals = {
        proto: i.proto, device: i.device,
        auto: i.auto ? "1" : "0",
        metric: i.metric, macaddr: i.macaddr, mtu: i.mtu,
        force_link: i.force_link ? "1" : "0",
      };
      if (i.proto === "static") {
        Object.assign(vals, {
          ipaddr: i.ipaddr, netmask: i.netmask, gateway: i.gateway, broadcast: i.broadcast,
          dns: i.dns.split(/\s+/).filter(Boolean),
          ip6addr: i.ip6addr, ip6gw: i.ip6gw, ip6assign: i.ip6assign,
        });
      } else if (i.proto === "dhcp" || i.proto === "dhcpv6") {
        Object.assign(vals, {
          hostname: i.hostname, defaultroute: i.defaultroute ? "1" : "0",
          peerdns: i.peerdns ? "1" : "0", delegate: i.delegate ? "1" : "0",
        });
      } else if (i.proto === "pppoe") {
        Object.assign(vals, {
          username: i.username, password: i.password, ac: i.ac, service: i.service,
          defaultroute: i.defaultroute ? "1" : "0", peerdns: i.peerdns ? "1" : "0",
        });
      }
      await uciSet("network", i.name, vals);
    }
    await uciCommit("network");

    // firewall bölge atamaları
    let fwDirty = false;
    for (const i of ifaces.value) {
      for (const z of zones.value) {
        const has = z.networks.includes(i.name);
        const want = i.zone === z.name;
        if (has && !want) { z.networks = z.networks.filter((n) => n !== i.name); fwDirty = true; }
        if (!has && want) { z.networks = [...z.networks, i.name]; fwDirty = true; }
      }
    }
    if (fwDirty) {
      for (const z of zones.value) await uciSet("firewall", z.section, { network: z.networks });
      await uciCommit("firewall");
      await exec("sh", ["-c", "/etc/init.d/firewall reload"]).catch(() => {});
    }
    await exec("sh", ["-c", "/etc/init.d/network reload"]).catch(() => {});
    await load();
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
      :title="`${i.name.toUpperCase()}${i.device ? ' · ' + i.device : ''}`"
      icon-name="Network"
    >
      <!-- Genel -->
      <FormRow label="Protokol"><SelectInput v-model="i.proto" :options="PROTO" /></FormRow>
      <FormRow label="Cihaz" hint="Fiziksel arayüz / bridge (örn. br-lan, eth1, pppoe-wan)"><TextInput v-model="i.device" /></FormRow>

      <template v-if="i.proto === 'static'">
        <FormRow label="IPv4 adresi"><TextInput v-model="i.ipaddr" /></FormRow>
        <FormRow label="IPv4 ağ maskesi"><TextInput v-model="i.netmask" /></FormRow>
        <FormRow label="IPv4 ağ geçidi"><TextInput v-model="i.gateway" /></FormRow>
        <FormRow label="IPv4 yayın (broadcast)" hint="İsteğe bağlı"><TextInput v-model="i.broadcast" /></FormRow>
        <FormRow label="DNS sunucuları" hint="Boşlukla ayrılmış"><TextInput v-model="i.dns" /></FormRow>
        <FormRow label="IPv6 adresi" hint="örn. 2001:db8::1/64"><TextInput v-model="i.ip6addr" /></FormRow>
        <FormRow label="IPv6 ağ geçidi"><TextInput v-model="i.ip6gw" /></FormRow>
        <FormRow label="IPv6 atama uzunluğu" hint="LAN'a dağıtılacak prefix (örn. 60)"><TextInput v-model="i.ip6assign" /></FormRow>
      </template>

      <template v-else-if="i.proto === 'dhcp' || i.proto === 'dhcpv6'">
        <FormRow label="Gönderilecek hostname"><TextInput v-model="i.hostname" /></FormRow>
        <FormRow label="Varsayılan ağ geçidini kullan"><Toggle v-model="i.defaultroute" /></FormRow>
        <FormRow label="Sağlayıcının DNS'ini kullan"><Toggle v-model="i.peerdns" /></FormRow>
        <FormRow label="IPv6 yönetimini devret (delegate)"><Toggle v-model="i.delegate" /></FormRow>
      </template>

      <template v-else-if="i.proto === 'pppoe'">
        <FormRow label="PAP/CHAP kullanıcı adı"><TextInput v-model="i.username" /></FormRow>
        <FormRow label="PAP/CHAP parolası"><TextInput v-model="i.password" type="password" /></FormRow>
        <FormRow label="Erişim yoğunlaştırıcı (AC)" hint="İsteğe bağlı"><TextInput v-model="i.ac" /></FormRow>
        <FormRow label="Servis adı" hint="İsteğe bağlı"><TextInput v-model="i.service" /></FormRow>
        <FormRow label="Varsayılan ağ geçidini kullan"><Toggle v-model="i.defaultroute" /></FormRow>
        <FormRow label="Sağlayıcının DNS'ini kullan"><Toggle v-model="i.peerdns" /></FormRow>
      </template>

      <!-- Güvenlik duvarı bölgesi -->
      <FormRow label="Güvenlik duvarı bölgesi" hint="Bu arayüzün atandığı firewall zone">
        <SelectInput v-model="i.zone" :options="zoneOptions" />
      </FormRow>

      <!-- Gelişmiş -->
      <FormRow label="Gelişmiş ayarlar"><Toggle v-model="i._adv" /></FormRow>
      <template v-if="i._adv">
        <FormRow label="Açılışta başlat (auto)"><Toggle v-model="i.auto" /></FormRow>
        <FormRow label="Bağlantı metriği (metric)" hint="Düşük = öncelikli"><TextInput v-model="i.metric" /></FormRow>
        <FormRow label="MAC adresini geçersiz kıl"><TextInput v-model="i.macaddr" mono /></FormRow>
        <FormRow label="MTU'yu geçersiz kıl"><TextInput v-model="i.mtu" /></FormRow>
        <FormRow label="Taşıyıcı olmadan da çalış (force_link)"><Toggle v-model="i.force_link" /></FormRow>
      </template>
    </Panel>

    <p v-if="!ifaces.length" class="text-[13px] text-muted">Arayüz bulunamadı.</p>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
