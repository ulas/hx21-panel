<script setup>
import { ref } from "vue";
import Panel from "../../components/Panel.vue";
import { exec } from "../../lib/exec";
import { Download, Upload, TriangleAlert } from "lucide-vue-next";

const busy = ref(false);
const msg = ref("");
const err = ref(false);

async function createBackup() {
  busy.value = true; msg.value = "Yedek oluşturuluyor…"; err.value = false;
  try {
    const name = `hx21-backup-${new Date().toISOString().slice(0, 10)}.tar.gz`;
    await exec("sh", ["-c", `sysupgrade -b /tmp/${name}`]);
    const r = await exec("sh", ["-c", `base64 /tmp/${name}`]);
    if (r.code !== 0 || !r.stdout) throw new Error("yedek okunamadı");
    const bin = atob(r.stdout.replace(/\s/g, ""));
    const buf = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) buf[i] = bin.charCodeAt(i);
    const url = URL.createObjectURL(new Blob([buf], { type: "application/gzip" }));
    const a = document.createElement("a");
    a.href = url; a.download = name; a.click();
    URL.revokeObjectURL(url);
    await exec("sh", ["-c", `rm -f /tmp/${name}`]).catch(() => {});
    msg.value = "Yedek indirildi: " + name;
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
}

const fileInput = ref(null);
async function restoreBackup(ev) {
  const file = ev.target.files[0];
  if (!file) return;
  if (!confirm("Yedek geri yüklensin mi? Mevcut ayarların üzerine yazılır ve router yeniden başlar.")) return;
  busy.value = true; msg.value = "Geri yükleniyor…"; err.value = false;
  try {
    const buf = new Uint8Array(await file.arrayBuffer());
    let bin = "";
    for (let i = 0; i < buf.length; i++) bin += String.fromCharCode(buf[i]);
    const b64 = btoa(bin);
    // base64 string'i parça parça dosyaya yaz (arg limiti için)
    await exec("sh", ["-c", "rm -f /tmp/restore.b64"]);
    const CH = 4000;
    for (let i = 0; i < b64.length; i += CH)
      await exec("sh", ["-c", `printf '%s' '${b64.slice(i, i + CH)}' >> /tmp/restore.b64`]);
    await exec("sh", ["-c", "base64 -d /tmp/restore.b64 > /tmp/restore.tar.gz && rm -f /tmp/restore.b64 && sysupgrade -r /tmp/restore.tar.gz"]);
    msg.value = "Geri yüklendi, router yeniden başlıyor.";
  } catch (e) { err.value = true; msg.value = "Hata: " + e.message; }
  busy.value = false;
  if (fileInput.value) fileInput.value.value = "";
}
</script>

<template>
  <div class="mx-auto max-w-[1120px] p-5">
    <Panel title="Yapılandırma Yedeği" icon-name="Archive">
      <p class="mb-3 text-[13px] text-ink/70">
        Tüm /etc/config ayarlarını içeren bir yedek (.tar.gz) indirir veya geri yükler.
      </p>
      <div class="flex flex-wrap gap-3">
        <button
          @click="createBackup" :disabled="busy"
          class="flex items-center gap-2 rounded-lg bg-acc px-4 py-2 text-[13px] font-semibold text-off hover:opacity-95 disabled:opacity-60"
        ><Download class="h-4 w-4" /> Yedek İndir</button>
        <button
          @click="$refs.fileInput.click()" :disabled="busy"
          class="flex items-center gap-2 rounded-lg border border-line px-4 py-2 text-[13px] font-semibold text-ink hover:bg-off disabled:opacity-60"
        ><Upload class="h-4 w-4" /> Yedek Geri Yükle</button>
        <input ref="fileInput" type="file" accept=".tar.gz,.gz" class="hidden" @change="restoreBackup" />
      </div>
      <p v-if="msg" class="mt-3 text-[12.5px]" :class="err ? 'text-danger' : 'text-sage'">{{ msg }}</p>
    </Panel>

    <Panel title="Fabrika Ayarları" icon-name="TriangleAlert">
      <div class="flex items-start gap-2 rounded-lg bg-[#fbf1ec] px-3 py-2.5 text-[12.5px] text-danger">
        <TriangleAlert class="mt-0.5 h-4 w-4 flex-none" />
        Fabrika sıfırlaması tüm ayarları siler. Önce yedek almanız önerilir.
      </div>
      <button
        @click="async () => { if(confirm('Tüm ayarlar silinip router sıfırlanacak. Emin misiniz?')) { await exec('sh',['-c','firstboot -y && reboot']); } }"
        :disabled="busy"
        class="mt-3 rounded-lg border border-danger px-4 py-2 text-[13px] font-semibold text-danger hover:bg-[#fbf1ec] disabled:opacity-60"
      >Fabrika Ayarlarına Dön</button>
    </Panel>
  </div>
</template>
