<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus } from "lucide-vue-next";

const pool = ref({ name: "lan", start: "100", limit: "150", leasetime: "12h", disabled: false });
const hosts = ref([]); // {name(section|null), hostname, mac, ip, _new, _del}
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);

const dirty = computed(
  () => JSON.stringify({ p: pool.value, h: hosts.value }) !== orig.value,
);

async function load() {
  const v = await uciGetAll("dhcp");
  const lan = v.lan || sectionsOfType(v, "dhcp")[0] || {};
  pool.value = {
    name: lan[".name"] || "lan",
    start: String(lan.start || "100"),
    limit: String(lan.limit || "150"),
    leasetime: lan.leasetime || "12h",
    disabled: lan.ignore === "1",
  };
  hosts.value = sectionsOfType(v, "host").map((h) => ({
    name: h[".name"],
    hostname: h.name || "",
    mac: Array.isArray(h.mac) ? h.mac[0] : h.mac || "",
    ip: h.ip || "",
    _del: false,
  }));
  orig.value = JSON.stringify({ p: pool.value, h: hosts.value });
}

function addHost() {
  hosts.value.push({ name: null, hostname: "", mac: "", ip: "", _new: true, _del: false });
}

async function save() {
  saving.value = true;
  msg.value = "";
  try {
    await uciSet("dhcp", pool.value.name, {
      start: pool.value.start,
      limit: pool.value.limit,
      leasetime: pool.value.leasetime,
      ignore: pool.value.disabled ? "1" : "0",
    });
    for (const h of hosts.value) {
      if (h._del && h.name) {
        await uciDelete("dhcp", h.name);
        continue;
      }
      if (h._del) continue;
      const vals = { name: h.hostname, mac: h.mac, ip: h.ip };
      if (h.name) await uciSet("dhcp", h.name, vals);
      else await uciAdd("dhcp", "host", vals);
    }
    await uciCommit("dhcp");
    await exec("sh", ["-c", "/etc/init.d/dnsmasq restart"]).catch(() => {});
    await load();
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
    <Panel title="DHCP Havuzu (LAN)" icon-name="Server">
      <FormRow label="DHCP etkin"><Toggle :model-value="!pool.disabled" @update:model-value="(v) => (pool.disabled = !v)" /></FormRow>
      <FormRow label="Başlangıç" hint="Havuzun ilk adresi (son oktet)"><TextInput v-model="pool.start" /></FormRow>
      <FormRow label="Limit" hint="Adres sayısı"><TextInput v-model="pool.limit" /></FormRow>
      <FormRow label="Kiralama süresi" hint="örn. 12h, 1d"><TextInput v-model="pool.leasetime" /></FormRow>
    </Panel>

    <Panel title="Statik Kiralama" icon-name="Users">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addHost">
          <Plus class="h-3.5 w-3.5" /> Ekle
        </button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead>
            <tr class="border-b border-line text-left text-muted">
              <th class="py-2 pr-3 font-semibold">Ad</th>
              <th class="py-2 pr-3 font-semibold">MAC</th>
              <th class="py-2 pr-3 font-semibold">IP</th>
              <th class="py-2 font-semibold"></th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(h, i) in hosts" :key="i" :class="h._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3"><TextInput v-model="h.hostname" /></td>
              <td class="py-1.5 pr-3"><TextInput v-model="h.mac" mono /></td>
              <td class="py-1.5 pr-3"><TextInput v-model="h.ip" /></td>
              <td class="py-1.5">
                <button class="rounded p-1.5 text-danger hover:bg-off" @click="h._del = !h._del">
                  <Trash2 class="h-4 w-4" />
                </button>
              </td>
            </tr>
            <tr v-if="!hosts.length"><td colspan="4" class="py-4 text-center text-muted">Statik kiralama yok.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
