<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import TextInput from "../../components/form/TextInput.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus, RefreshCw } from "lucide-vue-next";

const bvlans = ref([]); // bridge-vlan (DSA)
const svlans = ref([]); // switch_vlan (swconfig)
const liveInfo = ref("");
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ b: bvlans.value, s: svlans.value }) !== orig.value);

function lst(v) { return (Array.isArray(v) ? v : v ? [v] : []).join(" "); }
function toArr(s) { return s.split(/\s+/).map((x) => x.trim()).filter(Boolean); }

async function load() {
  const v = await uciGetAll("network");
  bvlans.value = sectionsOfType(v, "bridge-vlan").map((b) => ({
    section: b[".name"], device: b.device || "", vlan: String(b.vlan ?? ""),
    ports: lst(b.ports), _del: false,
  }));
  svlans.value = sectionsOfType(v, "switch_vlan").map((s) => ({
    section: s[".name"], device: s.device || "", vlan: String(s.vlan ?? ""),
    vid: String(s.vid ?? ""), ports: s.ports || "", _del: false,
  }));
  orig.value = JSON.stringify({ b: bvlans.value, s: svlans.value });
  loadLive();
}
async function loadLive() {
  try { const r = await exec("sh", ["-c", "bridge vlan show 2>/dev/null"]); liveInfo.value = r.stdout || "(bridge vlan desteklenmiyor)"; }
  catch { liveInfo.value = ""; }
}
function addB() { bvlans.value.push({ section: null, device: "br-lan", vlan: "", ports: "", _new: true, _del: false }); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const b of bvlans.value) {
      if (b._del && b.section) { await uciDelete("network", b.section); continue; }
      if (b._del) continue;
      const vals = { device: b.device, vlan: b.vlan, ports: toArr(b.ports) };
      if (b.section) await uciSet("network", b.section, vals);
      else await uciAdd("network", "bridge-vlan", vals);
    }
    for (const s of svlans.value) {
      if (s._del && s.section) { await uciDelete("network", s.section); continue; }
      if (s._del) continue;
      await uciSet("network", s.section, { device: s.device, vlan: s.vlan, vid: s.vid, ports: s.ports });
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
    <!-- Bridge VLAN (modern DSA) -->
    <Panel title="Bridge VLAN (DSA)" icon-name="Network">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addB"><Plus class="h-3.5 w-3.5" /> VLAN</button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Bridge cihazı</th><th class="py-2 pr-3 font-semibold">VLAN ID</th>
            <th class="py-2 pr-3 font-semibold">Portlar</th><th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(b, i) in bvlans" :key="i" :class="b._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3 w-32"><TextInput v-model="b.device" /></td>
              <td class="py-1.5 pr-3 w-20"><TextInput v-model="b.vlan" /></td>
              <td class="py-1.5 pr-3"><TextInput v-model="b.ports" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="b._del = !b._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!bvlans.length"><td colspan="4" class="py-3 text-center text-muted">Bridge VLAN yok.</td></tr>
          </tbody>
        </table>
      </div>
      <p class="mt-2 text-[12px] text-muted">Port biçimi: <code class="font-mono">lan1:u lan2:t eth0:t*</code> — <b>:u</b> etiketsiz, <b>:t</b> etiketli, <b>*</b> PVID.</p>
    </Panel>

    <!-- Eski switch_vlan (swconfig) -->
    <Panel v-if="svlans.length" title="Switch VLAN (swconfig — eski donanım)" icon-name="Network">
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Switch</th><th class="py-2 pr-3 font-semibold">VLAN</th>
            <th class="py-2 pr-3 font-semibold">VID</th><th class="py-2 pr-3 font-semibold">Portlar</th><th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(s, i) in svlans" :key="i" :class="s._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3 w-24"><TextInput v-model="s.device" /></td>
              <td class="py-1.5 pr-3 w-16"><TextInput v-model="s.vlan" /></td>
              <td class="py-1.5 pr-3 w-16"><TextInput v-model="s.vid" /></td>
              <td class="py-1.5 pr-3"><TextInput v-model="s.ports" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="s._del = !s._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel>

    <Panel title="Canlı Bridge VLAN Tablosu" icon-name="Layers">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="loadLive"><RefreshCw class="h-3.5 w-3.5" /> Yenile</button>
      </template>
      <pre class="max-h-[40vh] overflow-auto rounded-lg border border-line bg-beige p-3 font-mono text-[11.5px] leading-relaxed text-ink">{{ liveInfo }}</pre>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
