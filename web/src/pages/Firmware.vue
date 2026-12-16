<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Upload, TriangleAlert } from 'lucide-vue-next';
import { hx, session } from '../lib/api';
import { toastErr, ask, app } from '../lib/store';
import { bytes } from '../lib/util';
import { useJob } from '../lib/job';
import Toggle from '../ui/Toggle.vue';
import Field from '../ui/Field.vue';
import FileDrop from '../ui/FileDrop.vue';
import { watch } from 'vue';

const file = ref(null), prog = ref(0), uploading = ref(false), check = ref(null), checking = ref(false), keep = ref(true), done = ref(false);
const { job, start } = useJob();

watch(file, () => { check.value = null; });
function upload() {
  if (!file.value) return;
  uploading.value = true; prog.value = 0; check.value = null;
  const fd = new FormData();
  fd.append('sessionid', session.sid);
  fd.append('filename', '/tmp/hx21-firmware.bin');
  fd.append('filemode', '0600');
  fd.append('filedata', file.value);
  const x = new XMLHttpRequest();
  x.open('POST', '/cgi-bin/cgi-upload');
  x.upload.onprogress = (e) => { if (e.lengthComputable) prog.value = Math.round((e.loaded / e.total) * 100); };
  x.onload = async () => {
    uploading.value = false;
    let r = {};
    try { r = JSON.parse(x.responseText); } catch { /* */ }
    if (x.status !== 200 || r.failure || r.message) { toastErr(new Error(r.message || $t('Yükleme başarısız (HTTP {0})', x.status))); return; }
    verify();
  };
  x.onerror = () => { uploading.value = false; toastErr(new Error($t('Yükleme sırasında bağlantı kesildi'))); };
  x.send(fd);
}
async function verify() {
  checking.value = true;
  try { check.value = await hx('fw_check', {}, { timeout: 60000 }); } catch (e) { toastErr(e); } finally { checking.value = false; }
}
async function clear() { try { await hx('fw_clear'); } catch { /* */ } check.value = null; file.value = null; }
async function flash() {
  const ok = await ask({ title: $t('Firmware yaz'), danger: true, okText: $t('Yaz ve yeniden başlat'), typed: 'YAZ',
    text: `${file.value?.name || 'Firmware'} yazılacak. ${keep.value ? $t('Ayarlar korunacak.') : $t('TÜM AYARLAR SİLİNECEK, cihaz 192.168.1.1 adresine döner.')} İşlem birkaç dakika sürer; bu sırada cihazın gücünü kesmeyin.` });
  if (!ok) return;
  try { await start('fw_flash', { keep: keep.value }, $t('Firmware yazılıyor')); done.value = true; } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Firmware Yükseltme') }}</h1><p>{{ app.caps?.release || 'OpenWrt' }} {{ $t('· sysupgrade imajı yükleyin.') }}</p></div></div>
  <div v-if="done" class="panel center" style="padding:40px">
    <span class="spin" style="width:28px;height:28px" />
    <h2 style="margin-top:16px">{{ $t('Firmware yazılıyor') }}</h2>
    <p class="muted">Cihaz yazma bittiğinde kendiliğinden yeniden başlar (genellikle 2-4 dakika). Bu süre içinde gücü kesmeyin; sonra sayfayı yenileyin.</p>
    <pre class="logbox" style="text-align:left;max-height:200px" v-if="job.log">{{ job.log }}</pre>
  </div>
  <div v-else class="stack">
    <div class="panel">
      <div class="panel-h"><h2>{{ $t('Firmware imajı') }}</h2></div>
      <FileDrop v-model="file" :label="$t('Firmware imajı')" accept=".bin,.itb,.img,.gz" :disabled="uploading"
        :hint="$t('Yalnız bu cihaza ait *-sysupgrade.bin ya da .itb dosyası')" />
      <div class="row" style="margin-top:12px">
        <button class="btn btn-primary" :disabled="!file || uploading" @click="upload"><span v-if="uploading" class="spin" /><Upload v-else />{{ uploading ? $t('Yükleniyor %{0}', prog) : $t('Yükle ve doğrula') }}</button>
      </div>
      <div v-if="uploading" class="bar" style="margin-top:10px;max-width:560px"><i :style="{ width: prog + '%' }" /></div>
    </div>
    <div class="panel" v-if="checking"><span class="spin" /> {{ $t('İmaj doğrulanıyor…') }}</div>
    <div class="panel" v-if="check">
      <div class="kv">
        <span>{{ $t('Boyut') }}</span><b>{{ bytes(check.size) }}</b>
        <span>SHA256</span><b class="mono small" style="word-break:break-all">{{ check.sha256 || '—' }}</b>
        <span>{{ $t('Doğrulama') }}</span><b><span v-if="check.valid" class="badge ok">{{ $t('Bu cihaz için uygun') }}</span><span v-else class="badge off">{{ $t('Uygun değil') }}</span></b>
      </div>
      <pre v-if="check.output" class="logbox" style="margin-top:10px;max-height:160px">{{ check.output }}</pre>
      <div v-if="check.valid" class="form" style="margin-top:14px">
        <Field :label="$t('Ayarları koru')"><Toggle v-model="keep" :label="$t('Ayarları koru')" /></Field>
      </div>
      <p v-if="!keep && check.valid" class="note"><TriangleAlert style="width:16px;height:16px;vertical-align:-3px" /> Ayarlar korunmazsa panel de silinir; LuCI'li standart imajla açılır.</p>
      <div class="row" style="margin-top:14px">
        <button class="btn btn-ghost" @click="clear">{{ $t('Vazgeç ve dosyayı sil') }}</button>
        <button class="btn btn-primary right" :disabled="!check.valid" @click="flash">{{ $t('Firmware\'i yaz') }}</button>
      </div>
    </div>
  </div>
</template>
