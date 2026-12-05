<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import * as ubus from "../../lib/ubus";
import { RefreshCw, Wifi } from "lucide-vue-next";

const devices = ref([]);
const device = ref("");
const rows = ref([]);
const scanning = ref(false);
const error = ref("");

async function loadDevices() {
  try {
    const w = await ubus.call("network.wireless", "status", {});
    const d = [];
    for (const radio of Object.values(w || {}))
      for (const i of radio.interfaces || []) if (i.ifname) d.push(i.ifname);
    devices.value = d;
    if (d.length && !device.value) device.value = d[0];
  } catch (e) {
    error.value = e.message;
  }
}

async function scan() {
  if (!device.value) return;
  scanning.value = true;
  error.value = "";
  rows.value = [];
  try {
    const r = await ubus.call("iwinfo", "scan", { device: device.value });
    rows.value = (r.results || []).sort((a, b) => (b.signal || -999) - (a.signal || -999));
  } catch (e) {
    error.value = "Tarama başarısız: " + e.message;
  }
  scanning.value = false;
}

function enc(e) {
  if (!e || !e.enabled) return "Açık";
  const w = e.wpa || [];
  if (w.includes(3)) return "WPA3";
  if (w.includes(2)) return "WPA2";
  if (w.includes(1)) return "WPA";
  return "Şifreli";
}
onMounted(loadDevices);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Kablosuz Tarama" icon-name="Wifi">
      <div class="flex flex-wrap items-end gap-3">
        <div>
          <label class="mb-1 block text-[12px] text-muted">Radyo</label>
          <select
            v-model="device"
            class="rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
          >
            <option v-for="d in devices" :key="d" :value="d">{{ d }}</option>
          </select>
        </div>
        <button
          @click="scan"
          :disabled="scanning || !device"
          class="flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
        >
          <RefreshCw class="h-4 w-4" :class="scanning ? 'animate-spin' : ''" />
          {{ scanning ? "Taranıyor…" : "Tara" }}
        </button>
      </div>
      <p v-if="error" class="mt-3 text-[12.5px] text-danger">{{ error }}</p>

      <div v-if="rows.length" class="mt-4 overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead>
            <tr class="border-b border-line text-left text-muted">
              <th class="py-2 pr-3 font-semibold">SSID</th>
              <th class="py-2 pr-3 font-semibold">BSSID</th>
              <th class="py-2 pr-3 font-semibold">Kanal</th>
              <th class="py-2 pr-3 font-semibold">Sinyal</th>
              <th class="py-2 font-semibold">Güvenlik</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="(r, i) in rows" :key="i" class="border-b border-[#f4f2ec]">
              <td class="py-2 pr-3 font-semibold">{{ r.ssid || "(gizli)" }}</td>
              <td class="py-2 pr-3 font-mono text-[11.5px]">{{ r.bssid }}</td>
              <td class="py-2 pr-3">{{ r.channel }}</td>
              <td class="py-2 pr-3">{{ r.signal }} dBm</td>
              <td class="py-2">{{ enc(r.encryption) }}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel>
  </div>
</template>
