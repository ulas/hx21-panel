<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus } from "lucide-vue-next";

const PROTO = ["tcp", "udp", "tcp udp"];
const rules = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(rules.value) !== orig.value);

async function load() {
  const v = await uciGetAll("firewall");
  rules.value = sectionsOfType(v, "redirect")
    .filter((r) => (r.target || "DNAT") === "DNAT")
    .map((r) => ({
      name: r[".name"],
      label: r.name || "",
      proto: Array.isArray(r.proto) ? r.proto.join(" ") : r.proto || "tcp",
      sport: r.src_dport || "",
      dip: r.dest_ip || "",
      dport: r.dest_port || "",
      enabled: r.enabled !== "0",
      _del: false,
    }));
  orig.value = JSON.stringify(rules.value);
}
function addRow() {
  rules.value.push({ name: null, label: "", proto: "tcp", sport: "", dip: "", dport: "", enabled: true, _new: true, _del: false });
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const r of rules.value) {
      if (r._del && r.name) { await uciDelete("firewall", r.name); continue; }
      if (r._del) continue;
      const vals = {
        name: r.label, target: "DNAT", src: "wan", dest: "lan",
        proto: r.proto.split(" "), src_dport: r.sport,
        dest_ip: r.dip, dest_port: r.dport, enabled: r.enabled ? "1" : "0",
      };
      if (r.name) await uciSet("firewall", r.name, vals);
      else await uciAdd("firewall", "redirect", vals);
    }
    await uciCommit("firewall");
    await exec("sh", ["-c", "/etc/init.d/firewall reload"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Port Yönlendirme Kuralları" icon-name="ArrowRightLeft">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addRow">
          <Plus class="h-3.5 w-3.5" /> Kural Ekle
        </button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-2 font-semibold">Ad</th>
            <th class="py-2 pr-2 font-semibold">Protokol</th>
            <th class="py-2 pr-2 font-semibold">Dış Port</th>
            <th class="py-2 pr-2 font-semibold">Hedef IP</th>
            <th class="py-2 pr-2 font-semibold">Hedef Port</th>
            <th class="py-2 pr-2 font-semibold">Açık</th>
            <th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(r, i) in rules" :key="i" :class="r._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-2"><TextInput v-model="r.label" /></td>
              <td class="py-1.5 pr-2"><SelectInput v-model="r.proto" :options="PROTO" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="r.sport" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="r.dip" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="r.dport" /></td>
              <td class="py-1.5 pr-2"><input type="checkbox" v-model="r.enabled" class="h-4 w-4 accent-[var(--color-acc)]" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="r._del = !r._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!rules.length"><td colspan="7" class="py-4 text-center text-muted">Kural yok.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
