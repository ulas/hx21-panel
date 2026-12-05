<script setup>
import { ref } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { Power } from "lucide-vue-next";

const mac = ref("");
const iface = ref("br-lan");
const msg = ref("");
const err = ref(false);
const busy = ref(false);

async function send() {
  if (!mac.value.trim()) return;
  busy.value = true;
  msg.value = "";
  // etherwake veya wol paketlerinden biri
  for (const [cmd, params] of [
    ["etherwake", ["-i", iface.value, mac.value.trim()]],
    ["wol", [mac.value.trim()]],
  ]) {
    try {
      const r = await exec(cmd, params);
      if (r.code === 0) {
        err.value = false;
        msg.value = `Sihirli paket gönderildi (${cmd}).`;
        busy.value = false;
        return;
      }
    } catch {
      /* sıradakini dene */
    }
  }
  err.value = true;
  msg.value = "Gönderilemedi. `etherwake` veya `wol` paketi kurulu olmayabilir.";
  busy.value = false;
}
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Wake-on-LAN" icon-name="Power">
      <div class="flex flex-wrap items-end gap-3">
        <div>
          <label class="mb-1 block text-[12px] text-muted">MAC Adresi</label>
          <input
            v-model="mac"
            placeholder="AA:BB:CC:DD:EE:FF"
            class="w-56 rounded-lg border border-line bg-off px-3 py-2 font-mono text-[13px] outline-none focus:border-sage"
          />
        </div>
        <div>
          <label class="mb-1 block text-[12px] text-muted">Arayüz</label>
          <input
            v-model="iface"
            class="w-32 rounded-lg border border-line bg-off px-3 py-2 text-[13px] outline-none focus:border-sage"
          />
        </div>
        <button
          @click="send"
          :disabled="busy"
          class="flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
        >
          <Power class="h-4 w-4" /> Gönder
        </button>
      </div>
      <p v-if="msg" class="mt-3 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
    </Panel>
  </div>
</template>
