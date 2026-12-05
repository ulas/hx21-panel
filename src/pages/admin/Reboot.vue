<script setup>
import { ref } from "vue";
import Panel from "../../components/Panel.vue";
import { call } from "../../lib/ubus";
import { RotateCcw, TriangleAlert } from "lucide-vue-next";

const busy = ref(false);
const msg = ref("");

async function doReboot() {
  if (!confirm("Router yeniden başlatılsın mı? Bağlantı geçici olarak kesilecek.")) return;
  busy.value = true;
  msg.value = "Yeniden başlatma komutu gönderildi…";
  try {
    await call("system", "reboot", {});
    msg.value = "Router yeniden başlatılıyor. ~1-2 dakika sonra sayfayı yenileyin.";
  } catch (e) {
    msg.value = "Hata: " + e.message;
    busy.value = false;
  }
}
</script>

<template>
  <div class="mx-auto max-w-[760px] p-5">
    <Panel title="Yeniden Başlat" icon-name="RotateCcw">
      <div class="flex items-start gap-2 rounded-lg bg-[#fbf1ec] px-3 py-2.5 text-[12.5px] text-danger">
        <TriangleAlert class="mt-0.5 h-4 w-4 flex-none" />
        Yeniden başlatma sırasında tüm ağ bağlantıları kısa süreliğine kesilir.
      </div>
      <button
        @click="doReboot"
        :disabled="busy"
        class="mt-4 flex items-center gap-2 rounded-lg bg-danger px-4 py-2.5 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
      >
        <RotateCcw class="h-4 w-4" /> Routerı Yeniden Başlat
      </button>
      <p v-if="msg" class="mt-3 text-[12.5px] text-muted">{{ msg }}</p>
    </Panel>
  </div>
</template>
