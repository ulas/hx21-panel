<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus } from "lucide-vue-next";

const dnsmasqName = ref("");
const upstream = ref("");
const records = ref([]); // {name, host, ip, _del}
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ u: upstream.value, r: records.value }) !== orig.value);

async function load() {
  const v = await uciGetAll("dhcp");
  const dm = sectionsOfType(v, "dnsmasq")[0] || {};
  dnsmasqName.value = dm[".name"] || "";
  const srv = dm.server || [];
  upstream.value = (Array.isArray(srv) ? srv : [srv]).filter(Boolean).join("\n");
  records.value = sectionsOfType(v, "domain").map((d) => ({
    name: d[".name"], host: d.name || "", ip: d.ip || "", _del: false,
  }));
  orig.value = JSON.stringify({ u: upstream.value, r: records.value });
}

function addRow() { records.value.push({ name: null, host: "", ip: "", _new: true, _del: false }); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("dhcp", dnsmasqName.value, {
      server: upstream.value.split("\n").map((s) => s.trim()).filter(Boolean),
    });
    for (const r of records.value) {
      if (r._del && r.name) { await uciDelete("dhcp", r.name); continue; }
      if (r._del) continue;
      const vals = { name: r.host, ip: r.ip };
      if (r.name) await uciSet("dhcp", r.name, vals);
      else await uciAdd("dhcp", "domain", vals);
    }
    await uciCommit("dhcp");
    await exec("sh", ["-c", "/etc/init.d/dnsmasq restart"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Üst (Upstream) DNS Sunucuları" icon-name="Globe">
      <FormRow label="DNS sunucuları" hint="Her satıra bir adres — boşsa WAN'dan alınan kullanılır">
        <textarea v-model="upstream" rows="3"
          class="w-full max-w-sm rounded-lg border border-line bg-off px-3 py-2 font-mono text-[12.5px] outline-none focus:border-sage"></textarea>
      </FormRow>
    </Panel>

    <Panel title="Statik DNS Kayıtları (hostname → IP)" icon-name="BookMarked">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addRow">
          <Plus class="h-3.5 w-3.5" /> Ekle
        </button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Alan adı</th>
            <th class="py-2 pr-3 font-semibold">IP</th>
            <th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(r, i) in records" :key="i" :class="r._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3"><TextInput v-model="r.host" /></td>
              <td class="py-1.5 pr-3"><TextInput v-model="r.ip" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="r._del = !r._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!records.length"><td colspan="3" class="py-4 text-center text-muted">Kayıt yok.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>
    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
