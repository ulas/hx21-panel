<script setup>
import { onMounted, onUnmounted } from "vue";
import Panel from "../components/Panel.vue";
import { useDevices } from "../lib/devices";
import { fmtUptime } from "../lib/format";
import { RefreshCw, Wifi, Cable } from "lucide-vue-next";

const dev = useDevices();
onMounted(() => dev.start());
onUnmounted(() => dev.stop());

function leaseText(r) {
  if (!r.lease || r.lease < 0) return "—";
  return fmtUptime(r.lease);
}
function sigText(r) {
  return r.signal != null ? r.signal + " dBm" : "—";
}
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Cihaz Listesi" icon-name="Users">
      <template #actions>
        <button
          class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off"
          :disabled="dev.state.loading"
          @click="dev.load()"
        >
          <RefreshCw class="h-3.5 w-3.5" :class="dev.state.loading ? 'animate-spin' : ''" />
          Yenile
        </button>
      </template>

      <div class="mb-2 text-[12px] text-muted">
        {{ dev.state.rows.length }} cihaz
        <span v-if="dev.state.error" class="ml-2 text-danger">· {{ dev.state.error }}</span>
      </div>

      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead>
            <tr class="border-b border-line text-left text-muted">
              <th class="py-2 pr-3 font-semibold">Ad</th>
              <th class="py-2 pr-3 font-semibold">IP Adresi</th>
              <th class="py-2 pr-3 font-semibold">MAC</th>
              <th class="py-2 pr-3 font-semibold">Bağlantı</th>
              <th class="py-2 pr-3 font-semibold">Sinyal</th>
              <th class="py-2 font-semibold">Kiralama</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="r in dev.state.rows" :key="r.mac" class="border-b border-[#f4f2ec]">
              <td class="py-2 pr-3 font-semibold">{{ r.name || "—" }}</td>
              <td class="py-2 pr-3">{{ r.ip || "—" }}</td>
              <td class="py-2 pr-3 font-mono text-[11.5px]">{{ r.mac }}</td>
              <td class="py-2 pr-3">
                <span class="inline-flex items-center gap-1.5">
                  <Wifi v-if="r.iface.includes('GHz')" class="h-3.5 w-3.5 text-sage" />
                  <Cable v-else class="h-3.5 w-3.5 text-muted" />
                  {{ r.iface }}
                </span>
              </td>
              <td class="py-2 pr-3">{{ sigText(r) }}</td>
              <td class="py-2">{{ leaseText(r) }}</td>
            </tr>
            <tr v-if="!dev.state.rows.length && !dev.state.loading">
              <td colspan="6" class="py-6 text-center text-muted">Cihaz bulunamadı.</td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel>
  </div>
</template>
