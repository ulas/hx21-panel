<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus } from "lucide-vue-next";

const RA = [
  { value: "", label: "Devre dışı" },
  { value: "server", label: "Sunucu" },
  { value: "relay", label: "Aktarıcı (relay)" },
  { value: "hybrid", label: "Hibrit" },
];

const pools = ref([]);
const hosts = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ p: pools.value, h: hosts.value }) !== orig.value);

function b(v) { return v === "1" || v === 1; }
function lst(v) { return (Array.isArray(v) ? v : v ? [v] : []).join("\n"); }

async function load() {
  const v = await uciGetAll("dhcp");
  pools.value = sectionsOfType(v, "dhcp").map((p) => ({
    section: p[".name"], iface: p.interface || p[".name"],
    ignore: b(p.ignore),
    start: String(p.start ?? "100"), limit: String(p.limit ?? "150"),
    leasetime: p.leasetime || "12h",
    dynamicdhcp: p.dynamicdhcp === undefined ? true : b(p.dynamicdhcp),
    force: b(p.force),
    netmask: p.netmask || "",
    dhcp_option: lst(p.dhcp_option),
    ra: p.ra || "",
    dhcpv6: p.dhcpv6 || "",
    ra_management: String(p.ra_management ?? "1"),
    ndp: p.ndp || "",
    _adv: false,
  }));
  hosts.value = sectionsOfType(v, "host").map((h) => ({
    section: h[".name"], name: h.name || "",
    mac: Array.isArray(h.mac) ? h.mac.join(" ") : h.mac || "",
    ip: h.ip || "", leasetime: h.leasetime || "", _del: false,
  }));
  orig.value = JSON.stringify({ p: pools.value, h: hosts.value });
}
function addHost() { hosts.value.push({ section: null, name: "", mac: "", ip: "", leasetime: "", _new: true, _del: false }); }
function toList(s) { return s.split("\n").map((x) => x.trim()).filter(Boolean); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const p of pools.value) {
      await uciSet("dhcp", p.section, {
        ignore: p.ignore ? "1" : "0",
        start: p.start, limit: p.limit, leasetime: p.leasetime,
        dynamicdhcp: p.dynamicdhcp ? "1" : "0",
        force: p.force ? "1" : "0",
        netmask: p.netmask,
        dhcp_option: toList(p.dhcp_option),
        ra: p.ra, dhcpv6: p.dhcpv6, ra_management: p.ra_management, ndp: p.ndp,
      });
    }
    for (const h of hosts.value) {
      if (h._del && h.section) { await uciDelete("dhcp", h.section); continue; }
      if (h._del) continue;
      const vals = { name: h.name, mac: h.mac.split(/\s+/).filter(Boolean), ip: h.ip, leasetime: h.leasetime };
      if (h.section) await uciSet("dhcp", h.section, vals);
      else await uciAdd("dhcp", "host", vals);
    }
    await uciCommit("dhcp");
    await exec("sh", ["-c", "/etc/init.d/dnsmasq restart; /etc/init.d/odhcpd restart"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <!-- Havuzlar -->
    <Panel v-for="p in pools" :key="p.section" :title="`DHCP Havuzu — ${p.iface.toUpperCase()}`" icon-name="Server">
      <FormRow label="Bu arayüzü yok say (DHCP kapalı)"><Toggle v-model="p.ignore" /></FormRow>
      <template v-if="!p.ignore">
        <FormRow label="Başlangıç" hint="Havuzun ilk adresi (son oktet veya IP)"><TextInput v-model="p.start" /></FormRow>
        <FormRow label="Limit" hint="Verilecek adres sayısı"><TextInput v-model="p.limit" /></FormRow>
        <FormRow label="Kiralama süresi" hint="örn. 12h, 1d, infinite"><TextInput v-model="p.leasetime" /></FormRow>

        <FormRow label="Gelişmiş ayarlar"><Toggle v-model="p._adv" /></FormRow>
        <template v-if="p._adv">
          <FormRow label="Dinamik DHCP" hint="Kapalıysa yalnız statik kiralananlara ver"><Toggle v-model="p.dynamicdhcp" /></FormRow>
          <FormRow label="Zorla (force)" hint="Ağda başka DHCP olsa bile çalış"><Toggle v-model="p.force" /></FormRow>
          <FormRow label="IPv4 maskesini geçersiz kıl"><TextInput v-model="p.netmask" /></FormRow>
          <FormRow label="DHCP seçenekleri" hint="Her satıra bir tane, örn. 6,8.8.8.8">
            <textarea v-model="p.dhcp_option" rows="2" class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
          </FormRow>
          <FormRow label="IPv6 RA servisi"><SelectInput v-model="p.ra" :options="RA" /></FormRow>
          <FormRow label="DHCPv6 servisi"><SelectInput v-model="p.dhcpv6" :options="RA" /></FormRow>
          <FormRow label="NDP proxy"><SelectInput v-model="p.ndp" :options="[{value:'',label:'Devre dışı'},{value:'relay',label:'Relay'},{value:'hybrid',label:'Hibrit'}]" /></FormRow>
        </template>
      </template>
    </Panel>
    <p v-if="!pools.length" class="text-[13px] text-muted">DHCP havuzu bulunamadı.</p>

    <!-- Statik kiralamalar -->
    <Panel title="Statik Kiralamalar" icon-name="Users">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addHost"><Plus class="h-3.5 w-3.5" /> Ekle</button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-2 font-semibold">Ad</th><th class="py-2 pr-2 font-semibold">MAC</th>
            <th class="py-2 pr-2 font-semibold">IP</th><th class="py-2 pr-2 font-semibold">Kiralama</th><th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(h, i) in hosts" :key="i" :class="h._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-2"><TextInput v-model="h.name" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="h.mac" mono /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="h.ip" /></td>
              <td class="py-1.5 pr-2 w-24"><TextInput v-model="h.leasetime" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="h._del = !h._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!hosts.length"><td colspan="5" class="py-4 text-center text-muted">Statik kiralama yok.</td></tr>
          </tbody>
        </table>
      </div>
      <p class="mt-2 text-[12px] text-muted">MAC alanına boşlukla birden fazla adres yazılabilir. Kiralama boşsa havuz değeri kullanılır.</p>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
