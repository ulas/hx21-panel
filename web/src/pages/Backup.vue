<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Download, Upload, RotateCcw, TriangleAlert } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import FileDrop from '../ui/FileDrop.vue';

const busy = ref(''), file = ref(null);

async function download() {
  busy.value = 'b';
  try {
    const r = await hx('backup', {}, { timeout: 60000 });
    const bin = Uint8Array.from(atob(r.data), (c) => c.charCodeAt(0));
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([bin], { type: 'application/gzip' }));
    a.download = r.name;
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 5000);
    toast($t('Yedek indirildi'));
  } catch (e) { toastErr(e); } finally { busy.value = ''; }
}

async function restore() {
  const f = file.value;
  if (!f) return toastErr(new Error($t('Önce bir yedek dosyası seçin')));
  if (f.size > 3 * 1024 * 1024) return toastErr(new Error($t('Dosya çok büyük')));
  if (!(await ask({ title: $t('Yedeği geri yükle'), text: $t('{0} yüklenecek ve router yeniden başlayacak. Mevcut ayarların üzerine yazılır.', f.name), okText: $t('Geri yükle'), danger: true }))) return;
  busy.value = 'r';
  try {
    const buf = new Uint8Array(await f.arrayBuffer());
    let s = ''; for (let i = 0; i < buf.length; i += 0x8000) s += String.fromCharCode.apply(null, buf.subarray(i, i + 0x8000));
    await hx('restore', { data: btoa(s) }, { timeout: 60000 });
    toast($t('Yedek yüklendi, router yeniden başlıyor…'), 'ok', 10000);
  } catch (e) { toastErr(e); } finally { busy.value = ''; }
}

async function reset() {
  if (!(await ask({ title: $t('Fabrika ayarlarına dön'), text: $t('TÜM ayarlar silinir (Wi-Fi, parola, paketlerin ayarları). Router 192.168.1.1 adresiyle, parolasız açılır.'), okText: $t('Sıfırla'), danger: true, typed: 'SIFIRLA' }))) return;
  try { await hx('factory_reset', { confirm: 'SIFIRLA' }); toast($t('Sıfırlanıyor…'), 'ok', 10000); } catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Yedekleme') }}</h1><p>{{ $t('Ayarları dosyaya alın ya da dosyadan geri yükleyin.') }}</p></div></div>
  <div class="grid g2" style="align-items:start">
    <div class="panel">
      <div class="panel-h"><span class="ico"><Download /></span><h2>{{ $t('Yedek al') }}</h2></div>
      <p class="muted">/etc/config ve sysupgrade’in koruduğu tüm dosyalar .tar.gz olarak iner.</p>
      <div class="actions"><button class="btn btn-primary" :disabled="!!busy" @click="download"><span v-if="busy === 'b'" class="spin" /><Download v-else />{{ $t('Yedeği indir') }}</button></div>
    </div>
    <div class="panel">
      <div class="panel-h"><span class="ico"><Upload /></span><h2>{{ $t('Geri yükle') }}</h2></div>
      <FileDrop v-model="file" :label="$t('Yedek dosyası')" accept=".tar.gz,.tgz" :disabled="!!busy" :hint="$t('Bu panelden ya da LuCI\'den alınmış .tar.gz yedeği')" />
      <div class="actions"><button class="btn btn-dark" :disabled="!!busy || !file" @click="restore"><span v-if="busy === 'r'" class="spin" /><Upload v-else />{{ $t('Yükle ve yeniden başlat') }}</button></div>
    </div>
    <div class="panel">
      <div class="panel-h"><span class="ico"><RotateCcw /></span><h2>{{ $t('Fabrika ayarları') }}</h2></div>
      <div class="note"><TriangleAlert />{{ $t('Geri alınamaz. Önce yedek almanız önerilir.') }}</div>
      <div class="actions"><button class="btn btn-dark" @click="reset">{{ $t('Fabrika ayarlarına dön') }}</button></div>
    </div>
  </div>
</template>
