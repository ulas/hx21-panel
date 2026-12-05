<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import Field from "../../components/Field.vue";
import PkgHint from "../../components/PkgHint.vue";
import { checkInstalled } from "../../lib/pkg";
import { uciGetAll, uciSet, uciCommit, sectionsOfType } from "../../lib/uci";
import { exec } from "../../lib/exec";
import Toggle from "../../components/form/Toggle.vue";

const installed = ref(null);
const services = ref([]);
const msg = ref("");

async function detect() {
  installed.value = await checkInstalled({ config: "ddns", bin: "ddns" });
  if (installed.value) load();
}
async function load() {
  try {
    const v = await uciGetAll("ddns");
    services.value = sectionsOfType(v, "service").map((s) => ({
      name: s[".name"],
      enabled: s.enabled === "1",
      provider: s.service_name || "—",
      domain: s.domain || s.lookup_host || "—",
    }));
  } catch { services.value = []; }
}
async function toggle(s) {
  try {
    await uciSet("ddns", s.name, { enabled: s.enabled ? "1" : "0" });
    await uciCommit("ddns");
    await exec("sh", ["-c", "/etc/init.d/ddns restart"]).catch(() => {});
    msg.value = "Kaydedildi.";
  } catch (e) { msg.value = "Hata: " + e.message; }
}
onMounted(detect);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <PkgHint v-if="installed === false" pkg="ddns-scripts" title="Dinamik DNS (DDNS)" @installed="detect" />
    <template v-else-if="installed">
      <Panel title="Dinamik DNS Servisleri" icon-name="Globe">
        <div v-for="s in services" :key="s.name" class="flex items-center justify-between border-b border-[#f4f2ec] py-2.5 last:border-0">
          <div>
            <div class="text-[13.5px] font-semibold">{{ s.domain }}</div>
            <div class="text-[12px] text-muted">{{ s.provider }} · {{ s.name }}</div>
          </div>
          <Toggle v-model="s.enabled" @update:model-value="toggle(s)" />
        </div>
        <p v-if="!services.length" class="text-[13px] text-muted">
          Henüz DDNS servisi tanımlı değil. Yapılandırma için <code class="font-mono">/etc/config/ddns</code> dosyasını düzenleyin
          (Araçlar › Komut üzerinden <code class="font-mono">uci</code> ile de eklenebilir).
        </p>
        <p v-if="msg" class="mt-3 text-[12.5px] text-sage">{{ msg }}</p>
      </Panel>
    </template>
    <div v-else class="p-10 text-center text-[13px] text-muted">Kontrol ediliyor…</div>
  </div>
</template>
