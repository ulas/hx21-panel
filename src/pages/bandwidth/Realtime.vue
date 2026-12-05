<script setup>
import { ref, onMounted, onBeforeUnmount, computed } from "vue";
import Panel from "../../components/Panel.vue";
import SelectInput from "../../components/form/SelectInput.vue";
import { call } from "../../lib/ubus";
import { exec } from "../../lib/exec";
import { fmtRate } from "../../lib/format";

const devices = ref([]);
const dev = ref("");
const N = 60;
const rx = ref(Array(N).fill(0));
const tx = ref(Array(N).fill(0));
const curRx = ref(0);
const curTx = ref(0);
let last = null;
let timer = null;

const maxVal = computed(() => Math.max(1, ...rx.value, ...tx.value));
function path(arr) {
  const m = maxVal.value, w = 100 / (N - 1);
  return arr.map((v, i) => `${i === 0 ? "M" : "L"}${(i * w).toFixed(2)},${(40 - (v / m) * 38).toFixed(2)}`).join(" ");
}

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
      curRx.value = Math.max(0, (now.rx - last.rx) / dt);
      curTx.value = Math.max(0, (now.tx - last.tx) / dt);
      rx.value = [...rx.value.slice(1), curRx.value];
      tx.value = [...tx.value.slice(1), curTx.value];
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
      <div class="mb-3 flex gap-6">
        <div class="flex items-center gap-2 text-[13px]">
          <span class="h-2.5 w-2.5 rounded-full bg-sage"></span> İndirme
          <b class="font-mono">{{ fmtRate(curRx) }}</b>
        </div>
        <div class="flex items-center gap-2 text-[13px]">
          <span class="h-2.5 w-2.5 rounded-full bg-acc"></span> Yükleme
          <b class="font-mono">{{ fmtRate(curTx) }}</b>
        </div>
      </div>
      <svg viewBox="0 0 100 40" preserveAspectRatio="none" class="h-56 w-full rounded-lg bg-off">
        <path :d="path(rx)" fill="none" stroke="var(--color-sage)" stroke-width="0.8" vector-effect="non-scaling-stroke" />
        <path :d="path(tx)" fill="none" stroke="var(--color-acc)" stroke-width="0.8" vector-effect="non-scaling-stroke" />
      </svg>
      <p class="mt-2 text-[12px] text-muted">Arayüz: <span class="font-mono text-ink">{{ dev || "—" }}</span> · 1,5 sn aralıkla güncellenir</p>
    </Panel>
  </div>
</template>
