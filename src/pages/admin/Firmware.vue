<script setup>
import { ref, onMounted } from "vue";
import Panel from "../../components/Panel.vue";
import Field from "../../components/Field.vue";
import FormRow from "../../components/form/FormRow.vue";
import TextInput from "../../components/form/TextInput.vue";
import Toggle from "../../components/form/Toggle.vue";
import { call } from "../../lib/ubus";
import { exec } from "../../lib/exec";
import { HardDriveDownload, TriangleAlert } from "lucide-vue-next";

const info = ref({ model: "—", version: "—", kernel: "—" });
const url = ref("");
const keep = ref(true);
const busy = ref(false);
const msg = ref("");
const err = ref(false);

async function load() {
  try {
    const b = await call("system", "board", {});
    info.value = {
      model: b.model || "—",
      version: (b.release && b.release.description) || "—",
      kernel: b.kernel || "—",
    };
  } catch { /* yoksay */ }
}

async function flash() {
  if (!url.value.trim()) return;
  if (!confirm("Firmware yüklensin mi? Yanlış imaj routerı kullanılamaz hale getirebilir. Devam edilsin mi?")) return;
  busy.value = true; err.value = false; msg.value = "İmaj indiriliyor…";
  try {
    const flag = keep.value ? "" : "-n";
    const cmd = `cd /tmp && rm -f fw.bin && wget -O fw.bin "${url.value.trim()}" && echo DL_OK && sysupgrade ${flag} fw.bin`;
    const r = await exec("sh", ["-c", cmd]);
    if ((r.stdout || "").includes("DL_OK")) msg.value = "İmaj indirildi, sysupgrade başlatıldı. Router yeniden başlıyor.";
    else { err.value = true; msg.value = "İndirme/yükleme başarısız: " + (r.stderr || r.stdout || "bilinmeyen hata"); }
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}

onMounted(load);
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Mevcut Firmware" icon-name="Cpu">
      <Field label="Model" :value="info.model" />
      <Field label="Sürüm" :value="info.version" />
      <Field label="Çekirdek" :value="info.kernel" />
    </Panel>

    <Panel title="Firmware Yükle (sysupgrade)" icon-name="HardDriveDownload">
      <div class="mb-3 flex items-start gap-2 rounded-lg bg-[#fbf1ec] px-3 py-2.5 text-[12.5px] text-danger">
        <TriangleAlert class="mt-0.5 h-4 w-4 flex-none" />
        Sadece bu cihaza ait doğru sysupgrade imajını kullanın. Router imajı kendisi indirir (URL ile).
      </div>
      <FormRow label="Firmware URL" hint="Doğrudan .bin bağlantısı">
        <TextInput v-model="url" placeholder="https://…/openwrt-…-sysupgrade.bin" />
      </FormRow>
      <FormRow label="Ayarları koru" hint="Kapalıysa temiz kurulum (-n)">
        <Toggle v-model="keep" />
      </FormRow>
      <button
        @click="flash" :disabled="busy"
        class="mt-2 flex items-center gap-2 rounded-lg bg-danger px-4 py-2.5 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
      ><HardDriveDownload class="h-4 w-4" /> {{ busy ? "İşleniyor…" : "İndir ve Yükle" }}</button>
      <p v-if="msg" class="mt-3 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
    </Panel>
  </div>
</template>
