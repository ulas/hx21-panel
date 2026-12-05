<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import TextInput from "../../components/form/TextInput.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus } from "lucide-vue-next";

const routes = ref([]);
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(routes.value) !== orig.value);

async function load() {
  const v = await uciGetAll("network");
  routes.value = sectionsOfType(v, "route").map((r) => ({
    name: r[".name"], iface: r.interface || "lan", target: r.target || "",
    netmask: r.netmask || "255.255.255.0", gateway: r.gateway || "", _del: false,
  }));
  orig.value = JSON.stringify(routes.value);
}
function addRow() {
  routes.value.push({ name: null, iface: "lan", target: "", netmask: "255.255.255.0", gateway: "", _new: true, _del: false });
}
async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const r of routes.value) {
      if (r._del && r.name) { await uciDelete("network", r.name); continue; }
      if (r._del) continue;
      const vals = { interface: r.iface, target: r.target, netmask: r.netmask, gateway: r.gateway };
      if (r.name) await uciSet("network", r.name, vals);
      else await uciAdd("network", "route", vals);
    }
    await uciCommit("network");
    await exec("sh", ["-c", "/etc/init.d/network reload"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Statik Yönlendirmeler" icon-name="Milestone">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addRow">
          <Plus class="h-3.5 w-3.5" /> Ekle
        </button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-2 font-semibold">Arayüz</th><th class="py-2 pr-2 font-semibold">Hedef ağ</th>
            <th class="py-2 pr-2 font-semibold">Maske</th><th class="py-2 pr-2 font-semibold">Ağ geçidi</th>
            <th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(r, i) in routes" :key="i" :class="r._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-2"><TextInput v-model="r.iface" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="r.target" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="r.netmask" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="r.gateway" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="r._del = !r._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!routes.length"><td colspan="5" class="py-4 text-center text-muted">Statik yönlendirme yok.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
