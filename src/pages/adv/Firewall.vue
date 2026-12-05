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

const POL = ["ACCEPT", "REJECT", "DROP"];
const PROTO = ["tcp udp", "tcp", "udp", "icmp", "all"];

const defName = ref("");
const def = ref({ input: "ACCEPT", output: "ACCEPT", forward: "REJECT", syn: true, invalid: false, offload: false, offload_hw: false });
const zones = ref([]);
const fwds = ref([]);
const rules = ref([]);
const zoneNames = computed(() => zones.value.filter((z) => !z._del).map((z) => z.name));
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify({ d: def.value, z: zones.value, f: fwds.value, r: rules.value }) !== orig.value);

function b(v) { return v === "1" || v === 1; }
function asList(v) { return Array.isArray(v) ? v : v ? [v] : []; }

async function load() {
  const v = await uciGetAll("firewall");
  const d = sectionsOfType(v, "defaults")[0] || {};
  defName.value = d[".name"] || "";
  def.value = {
    input: d.input || "ACCEPT", output: d.output || "ACCEPT", forward: d.forward || "REJECT",
    syn: d.synflood_protect !== "0", invalid: b(d.drop_invalid),
    offload: b(d.flow_offloading), offload_hw: b(d.flow_offloading_hw),
  };
  zones.value = sectionsOfType(v, "zone").map((z) => ({
    section: z[".name"], name: z.name || z[".name"],
    network: asList(z.network).join(" "),
    input: z.input || "ACCEPT", output: z.output || "ACCEPT", forward: z.forward || "REJECT",
    masq: b(z.masq), mtu_fix: b(z.mtu_fix), _del: false,
  }));
  fwds.value = sectionsOfType(v, "forwarding").map((f) => ({
    section: f[".name"], src: f.src || "", dest: f.dest || "", _del: false,
  }));
  rules.value = sectionsOfType(v, "rule").map((r) => ({
    section: r[".name"], name: r.name || "",
    src: r.src || "", dest: r.dest || "",
    proto: Array.isArray(r.proto) ? r.proto.join(" ") : r.proto || "tcp udp",
    dest_port: r.dest_port || "", target: r.target || "ACCEPT",
    enabled: r.enabled !== "0", _del: false,
  }));
  orig.value = JSON.stringify({ d: def.value, z: zones.value, f: fwds.value, r: rules.value });
}

function addZone() { zones.value.push({ section: null, name: "", network: "", input: "ACCEPT", output: "ACCEPT", forward: "REJECT", masq: false, mtu_fix: false, _new: true, _del: false }); }
function addFwd() { fwds.value.push({ section: null, src: "", dest: "", _new: true, _del: false }); }
function addRule() { rules.value.push({ section: null, name: "", src: "wan", dest: "", proto: "tcp udp", dest_port: "", target: "ACCEPT", enabled: true, _new: true, _del: false }); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    await uciSet("firewall", defName.value, {
      input: def.value.input, output: def.value.output, forward: def.value.forward,
      synflood_protect: def.value.syn ? "1" : "0", drop_invalid: def.value.invalid ? "1" : "0",
      flow_offloading: def.value.offload ? "1" : "0", flow_offloading_hw: def.value.offload_hw ? "1" : "0",
    });
    for (const z of zones.value) {
      if (z._del && z.section) { await uciDelete("firewall", z.section); continue; }
      if (z._del) continue;
      const vals = {
        name: z.name, network: z.network.split(/\s+/).filter(Boolean),
        input: z.input, output: z.output, forward: z.forward,
        masq: z.masq ? "1" : "0", mtu_fix: z.mtu_fix ? "1" : "0",
      };
      if (z.section) await uciSet("firewall", z.section, vals);
      else await uciAdd("firewall", "zone", vals);
    }
    for (const f of fwds.value) {
      if (f._del && f.section) { await uciDelete("firewall", f.section); continue; }
      if (f._del) continue;
      const vals = { src: f.src, dest: f.dest };
      if (f.section) await uciSet("firewall", f.section, vals);
      else await uciAdd("firewall", "forwarding", vals);
    }
    for (const r of rules.value) {
      if (r._del && r.section) { await uciDelete("firewall", r.section); continue; }
      if (r._del) continue;
      const vals = {
        name: r.name, src: r.src, dest: r.dest, proto: r.proto.split(/\s+/).filter(Boolean),
        dest_port: r.dest_port, target: r.target, enabled: r.enabled ? "1" : "0",
      };
      if (r.section) await uciSet("firewall", r.section, vals);
      else await uciAdd("firewall", "rule", vals);
    }
    await uciCommit("firewall");
    await exec("sh", ["-c", "/etc/init.d/firewall reload"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi, güvenlik duvarı yeniden yüklendi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <!-- Genel -->
    <Panel title="Genel Politikalar" icon-name="Shield">
      <FormRow label="Gelen (Input)"><SelectInput v-model="def.input" :options="POL" /></FormRow>
      <FormRow label="Giden (Output)"><SelectInput v-model="def.output" :options="POL" /></FormRow>
      <FormRow label="İletilen (Forward)"><SelectInput v-model="def.forward" :options="POL" /></FormRow>
      <FormRow label="SYN-flood koruması"><Toggle v-model="def.syn" /></FormRow>
      <FormRow label="Geçersiz paketleri düşür"><Toggle v-model="def.invalid" /></FormRow>
      <FormRow label="Yazılımsal akış hızlandırma"><Toggle v-model="def.offload" /></FormRow>
      <FormRow label="Donanımsal akış hızlandırma"><Toggle v-model="def.offload_hw" /></FormRow>
    </Panel>

    <!-- Bölgeler -->
    <Panel title="Bölgeler (Zones)" icon-name="Layers">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addZone"><Plus class="h-3.5 w-3.5" /> Bölge</button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-2 font-semibold">Ad</th><th class="py-2 pr-2 font-semibold">Ağlar</th>
            <th class="py-2 pr-2 font-semibold">Gelen</th><th class="py-2 pr-2 font-semibold">Giden</th>
            <th class="py-2 pr-2 font-semibold">İletilen</th><th class="py-2 pr-2 font-semibold">NAT</th>
            <th class="py-2 pr-2 font-semibold">MSS</th><th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(z, i) in zones" :key="i" :class="z._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-2 w-24"><TextInput v-model="z.name" /></td>
              <td class="py-1.5 pr-2"><TextInput v-model="z.network" /></td>
              <td class="py-1.5 pr-2"><SelectInput v-model="z.input" :options="POL" /></td>
              <td class="py-1.5 pr-2"><SelectInput v-model="z.output" :options="POL" /></td>
              <td class="py-1.5 pr-2"><SelectInput v-model="z.forward" :options="POL" /></td>
              <td class="py-1.5 pr-2 text-center"><input type="checkbox" v-model="z.masq" class="h-4 w-4 accent-[var(--color-acc)]" /></td>
              <td class="py-1.5 pr-2 text-center"><input type="checkbox" v-model="z.mtu_fix" class="h-4 w-4 accent-[var(--color-acc)]" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="z._del = !z._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel>

    <!-- Yönlendirmeler -->
    <Panel title="Bölge Yönlendirmeleri (Forwardings)" icon-name="ArrowRightLeft">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addFwd"><Plus class="h-3.5 w-3.5" /> Yönlendirme</button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Kaynak bölge</th><th class="py-2 pr-3 font-semibold">Hedef bölge</th><th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(f, i) in fwds" :key="i" :class="f._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-3 w-48"><SelectInput v-model="f.src" :options="zoneNames" /></td>
              <td class="py-1.5 pr-3 w-48"><SelectInput v-model="f.dest" :options="zoneNames" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="f._del = !f._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!fwds.length"><td colspan="3" class="py-3 text-center text-muted">Yönlendirme yok.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>

    <!-- Trafik kuralları -->
    <Panel title="Trafik Kuralları" icon-name="ShieldBan">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addRule"><Plus class="h-3.5 w-3.5" /> Kural</button>
      </template>
      <div class="overflow-x-auto">
        <table class="w-full text-[12px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-2 font-semibold">Ad</th><th class="py-2 pr-2 font-semibold">Kaynak</th>
            <th class="py-2 pr-2 font-semibold">Hedef</th><th class="py-2 pr-2 font-semibold">Proto</th>
            <th class="py-2 pr-2 font-semibold">Hedef Port</th><th class="py-2 pr-2 font-semibold">Eylem</th>
            <th class="py-2 pr-2 font-semibold">Açık</th><th class="py-2 font-semibold"></th>
          </tr></thead>
          <tbody>
            <tr v-for="(r, i) in rules" :key="i" :class="r._del ? 'opacity-40 line-through' : ''" class="border-b border-[#f4f2ec]">
              <td class="py-1.5 pr-2"><TextInput v-model="r.name" /></td>
              <td class="py-1.5 pr-2 w-28"><SelectInput v-model="r.src" :options="zoneNames" /></td>
              <td class="py-1.5 pr-2 w-28"><SelectInput v-model="r.dest" :options="['', ...zoneNames]" /></td>
              <td class="py-1.5 pr-2"><SelectInput v-model="r.proto" :options="PROTO" /></td>
              <td class="py-1.5 pr-2 w-20"><TextInput v-model="r.dest_port" /></td>
              <td class="py-1.5 pr-2"><SelectInput v-model="r.target" :options="POL" /></td>
              <td class="py-1.5 pr-2 text-center"><input type="checkbox" v-model="r.enabled" class="h-4 w-4 accent-[var(--color-acc)]" /></td>
              <td class="py-1.5"><button class="rounded p-1.5 text-danger hover:bg-off" @click="r._del = !r._del"><Trash2 class="h-4 w-4" /></button></td>
            </tr>
            <tr v-if="!rules.length"><td colspan="8" class="py-3 text-center text-muted">Kural yok.</td></tr>
          </tbody>
        </table>
      </div>
      <p class="mt-2 text-[12px] text-muted">Hedef boş = cihazın kendisi (input). Port yönlendirme kuralları ayrı sayfada.</p>
    </Panel>

    <div class="mx-auto max-w-[1120px]">
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </div>
  </div>
</template>
