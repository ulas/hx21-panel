<script setup>
import { ref, onMounted, onBeforeUnmount } from "vue";
import Panel from "../../components/Panel.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import RealtimeChart from "../../components/RealtimeChart.vue";
import { call } from "../../lib/ubus";
import { exec } from "../../lib/exec";

const devices = ref([]);
const dev = ref("");
const N = 60;
const rx = ref(Array(N).fill(0));
const tx = ref(Array(N).fill(0));
let last = null;
let timer = null;

async function loadDevices() {
  try {
    const r = await exec("sh", ["-c", "ls -1 /sys/class/net | grep -vE '^(lo)$'"]);
    devices.value = (r.stdout || "").split("\n").map((s) => s.trim()).filter(Boolean);
    if (!dev.value && devices.value.length)
      dev.value = devices.value.find((d) => d.startsWith("br-lan")) || devices.value.find((d) => d.includes("wan")) || devices.value[0];
  } catch { /* yoksay */ }
}
async function tick() {
  if (!dev.value) return;
  try {
    const s = await call("network.device", "status", { name: dev.value });
    const st = s.statistics || {};
    const now = { rx: st.rx_bytes || 0, tx: st.tx_bytes || 0, t: Date.now() };
    if (last && now.t > last.t) {
      const dt = (now.t - last.t) / 1000;
      rx.value = [...rx.value.slice(1), Math.max(0, (now.rx - last.rx) / dt)];
      tx.value = [...tx.value.slice(1), Math.max(0, (now.tx - last.tx) / dt)];
    }
    last = now;
  } catch { /* yoksay */ }
}
function onDevChange() { last = null; rx.value = Array(N).fill(0); tx.value = Array(N).fill(0); }

onMounted(async () => { await loadDevices(); await tick(); timer = setInterval(tick, 1500); });
onBeforeUnmount(() => clearInterval(timer));
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Gerçek Zamanlı Trafik" icon-name="Activity">
      <template #actions>
        <div class="w-44"><SelectInput v-model="dev" :options="devices" @update:model-value="onDevChange" /></div>
      </template>
      <RealtimeChart :rx="rx" :tx="tx" :height="260" />
      <p class="mt-2 text-[12px] text-muted">Arayüz: <span class="font-mono text-ink">{{ dev || "—" }}</span> · 1,5 sn aralıkla güncellenir</p>
    </Panel>
  </div>
</template>
