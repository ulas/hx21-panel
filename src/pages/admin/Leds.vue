<script setup>
import { ref, computed, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import SaveBar from "../../components/form/SaveBar.vue";
import { uciGetAll, uciSet, uciAdd, uciDelete, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import { Trash2, Plus } from "lucide-vue-next";

const TRIGGERS = [
  { value: "none", label: "Yok (manuel)" },
  { value: "default-on", label: "Sürekli açık" },
  { value: "timer", label: "Zamanlayıcı (yanıp sönme)" },
  { value: "heartbeat", label: "Kalp atışı" },
  { value: "netdev", label: "Ağ aktivitesi (netdev)" },
  { value: "mmc0", label: "Depolama (mmc0)" },
  { value: "phy0tpt", label: "Kablosuz aktivite (phy0tpt)" },
];

const leds = ref([]);
const sysleds = ref([]); // /sys/class/leds
const orig = ref("");
const saving = ref(false);
const msg = ref("");
const err = ref(false);
const dirty = computed(() => JSON.stringify(leds.value) !== orig.value);
const ledOptions = computed(() => ["", ...sysleds.value]);

function lst(v) { return (Array.isArray(v) ? v : v ? [v] : []).join(" "); }
function toArr(s) { return s.split(/\s+/).map((x) => x.trim()).filter(Boolean); }

async function load() {
  try {
    const r = await exec("sh", ["-c", "ls -1 /sys/class/leds 2>/dev/null"]);
    sysleds.value = (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
  } catch { sysleds.value = []; }
  const v = await uciGetAll("system");
  leds.value = sectionsOfType(v, "led").map((l) => ({
    section: l[".name"], name: l.name || l[".name"], sysfs: l.sysfs || "",
    trigger: l.trigger || "none",
    delayon: String(l.delayon ?? ""), delayoff: String(l.delayoff ?? ""),
    dev: l.dev || "", mode: lst(l.mode), default: l.default === "1", _del: false,
  }));
  orig.value = JSON.stringify(leds.value);
}
function addLed() { leds.value.push({ section: null, name: "", sysfs: "", trigger: "none", delayon: "", delayoff: "", dev: "", mode: "", default: false, _new: true, _del: false }); }

async function save() {
  saving.value = true; msg.value = "";
  try {
    for (const l of leds.value) {
      if (l._del && l.section) { await uciDelete("system", l.section); continue; }
      if (l._del) continue;
      const vals = { name: l.name, sysfs: l.sysfs, trigger: l.trigger, default: l.default ? "1" : "0" };
      if (l.trigger === "timer") { vals.delayon = l.delayon; vals.delayoff = l.delayoff; }
      if (l.trigger === "netdev") { vals.dev = l.dev; vals.mode = toArr(l.mode); }
      if (l.section) await uciSet("system", l.section, vals);
      else await uciAdd("system", "led", vals);
    }
    await uciCommit("system");
    await exec("sh", ["-c", "/etc/init.d/led restart 2>/dev/null; reload_config"]).catch(() => {});
    await load();
    err.value = false; msg.value = "Kaydedildi.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  saving.value = false;
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="LED Yapılandırması" icon-name="Activity">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="addLed"><Plus class="h-3.5 w-3.5" /> LED</button>
      </template>
      <div v-for="(l, i) in leds" :key="i" :class="l._del ? 'opacity-40' : ''" class="mb-3 rounded-lg border border-line p-3">
        <div class="mb-2 flex items-center justify-between">
          <TextInput v-model="l.name" />
          <button class="ml-2 rounded p-1.5 text-danger hover:bg-off" @click="l._del = !l._del"><Trash2 class="h-4 w-4" /></button>
        </div>
        <FormRow label="LED (sysfs)">
          <SelectInput v-if="sysleds.length" v-model="l.sysfs" :options="ledOptions" />
          <TextInput v-else v-model="l.sysfs" />
        </FormRow>
        <FormRow label="Tetikleyici"><SelectInput v-model="l.trigger" :options="TRIGGERS" /></FormRow>
        <template v-if="l.trigger === 'timer'">
          <FormRow label="Açık süresi (ms)"><TextInput v-model="l.delayon" /></FormRow>
          <FormRow label="Kapalı süresi (ms)"><TextInput v-model="l.delayoff" /></FormRow>
        </template>
        <template v-if="l.trigger === 'netdev'">
          <FormRow label="Arayüz (dev)"><TextInput v-model="l.dev" /></FormRow>
          <FormRow label="Mod" hint="link tx rx (boşlukla)"><TextInput v-model="l.mode" /></FormRow>
        </template>
      </div>
      <p v-if="!leds.length" class="text-[13px] text-muted">Tanımlı LED yok. “LED” ile ekleyin.</p>
      <SaveBar :dirty="dirty" :saving="saving" :msg="msg" :err="err" @save="save" @reset="load" />
    </Panel>
  </div>
</template>
