<script setup>
import { ref } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { Play, TriangleAlert } from "lucide-vue-next";

const cmd = ref("");
const out = ref("");
const running = ref(false);

async function run() {
  if (!cmd.value.trim()) return;
  running.value = true;
  out.value = "Çalışıyor…";
  try {
    const r = await exec("sh", ["-c", cmd.value]);
    out.value =
      (r.stdout || "") + (r.stderr ? "\n" + r.stderr : "") + `\n[çıkış kodu: ${r.code}]`;
  } catch (e) {
    out.value = "Hata: " + e.message;
  }
  running.value = false;
}
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Komut" icon-name="SlidersHorizontal">
      <div
        class="mb-3 flex items-center gap-2 rounded-lg bg-[#fbf1ec] px-3 py-2 text-[12px] text-danger"
      >
        <TriangleAlert class="h-4 w-4 flex-none" />
        Bu kutu routerda kök yetkisiyle komut çalıştırır. Dikkatli kullan.
      </div>
      <textarea
        v-model="cmd"
        rows="3"
        placeholder="örn. ubus list; cat /etc/openwrt_release"
        class="w-full rounded-lg border border-line bg-off px-3 py-2 font-mono text-[13px] outline-none focus:border-sage"
      ></textarea>
      <button
        @click="run"
        :disabled="running"
        class="mt-3 flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
      >
        <Play class="h-4 w-4" /> {{ running ? "Çalışıyor…" : "Çalıştır" }}
      </button>
      <pre
        v-if="out"
        class="mt-4 max-h-[55vh] overflow-auto rounded-lg border border-line bg-ink/95 p-3 font-mono text-[11.5px] leading-relaxed text-off"
      >{{ out }}</pre>
    </Panel>
  </div>
</template>
