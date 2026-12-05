<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { RefreshCw, Play, Square, RotateCw } from "lucide-vue-next";

const services = ref([]);
const loading = ref(false);
const busy = ref("");
const msg = ref("");

async function load() {
  loading.value = true; msg.value = "";
  try {
    // tek seferde: ad + enabled durumu
    const r = await exec("sh", ["-c",
      'for s in /etc/init.d/*; do n=$(basename "$s"); if "$s" enabled 2>/dev/null; then e=1; else e=0; fi; echo "$n $e"; done']);
    services.value = (r.stdout || "").split("\n").map((l) => l.trim()).filter(Boolean).map((l) => {
      const [name, e] = l.split(/\s+/);
      return { name, enabled: e === "1" };
    });
  } catch (e) { msg.value = "Alınamadı: " + e.message; }
  loading.value = false;
}

async function act(svc, action) {
  busy.value = svc.name + action; msg.value = "";
  const cmd = {
    start: `/etc/init.d/${svc.name} start`,
    stop: `/etc/init.d/${svc.name} stop`,
    restart: `/etc/init.d/${svc.name} restart`,
    enable: `/etc/init.d/${svc.name} enable`,
    disable: `/etc/init.d/${svc.name} disable`,
  }[action];
  try {
    await exec("sh", ["-c", cmd]);
    if (action === "enable") svc.enabled = true;
    if (action === "disable") svc.enabled = false;
    msg.value = `${svc.name}: ${action} tamam.`;
  } catch (e) { msg.value = `${svc.name}: hata — ${e.message}`; }
  busy.value = "";
}
onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Servisler (Başlangıç)" icon-name="Settings">
      <template #actions>
        <button class="flex items-center gap-1.5 rounded-md border border-line px-2.5 py-1 text-[11.5px] text-ink/70 hover:bg-off" @click="load">
          <RefreshCw class="h-3.5 w-3.5" :class="loading ? 'animate-spin' : ''" /> Yenile
        </button>
      </template>
      <p v-if="msg" class="mb-2 text-[12.5px] text-muted">{{ msg }}</p>
      <div class="overflow-x-auto">
        <table class="w-full text-[12.5px]">
          <thead><tr class="border-b border-line text-left text-muted">
            <th class="py-2 pr-3 font-semibold">Servis</th>
            <th class="py-2 pr-3 font-semibold">Açılışta</th>
            <th class="py-2 font-semibold">İşlemler</th>
          </tr></thead>
          <tbody>
            <tr v-for="s in services" :key="s.name" class="border-b border-[#f4f2ec]">
              <td class="py-2 pr-3 font-mono">{{ s.name }}</td>
              <td class="py-2 pr-3">
                <button
                  @click="act(s, s.enabled ? 'disable' : 'enable')"
                  class="rounded-full px-2 py-0.5 text-[11px] font-semibold"
                  :class="s.enabled ? 'bg-sage/20 text-acc' : 'bg-track text-muted'"
                >{{ s.enabled ? "Etkin" : "Devre dışı" }}</button>
              </td>
              <td class="py-2">
                <div class="flex gap-1.5">
                  <button @click="act(s,'start')" :disabled="busy" title="Başlat" class="rounded p-1 text-sage hover:bg-off"><Play class="h-4 w-4" /></button>
                  <button @click="act(s,'restart')" :disabled="busy" title="Yeniden başlat" class="rounded p-1 text-ink/70 hover:bg-off"><RotateCw class="h-4 w-4" /></button>
                  <button @click="act(s,'stop')" :disabled="busy" title="Durdur" class="rounded p-1 text-danger hover:bg-off"><Square class="h-4 w-4" /></button>
                </div>
              </td>
            </tr>
            <tr v-if="!services.length && !loading"><td colspan="3" class="py-4 text-center text-muted">Servis bulunamadı.</td></tr>
          </tbody>
        </table>
      </div>
    </Panel>
  </div>
</template>
