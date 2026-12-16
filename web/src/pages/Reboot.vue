<script setup>
import { t as $t } from '../lib/i18n';
import { onUnmounted, ref } from 'vue';
import { Power, CircleCheck } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toastErr, ask } from '../lib/store';

const phase = ref(''), secs = ref(0);
let t = null;
onUnmounted(() => clearInterval(t));
// router açıldıktan sonra paneli baştan yükle (oturum ve yetenekler yeniden okunur), giriş sayfasıyla aç
function relogin() { location.replace(location.pathname + '#/login'); location.reload(); }

async function reboot() {
  if (!(await ask({ title: $t('Yeniden başlat'), text: 'Router yeniden başlayacak; internet ve Wi-Fi yaklaşık 1–2 dakika kesilir.', okText: $t('Yeniden başlat'), danger: true }))) return;
  try { await hx('reboot'); } catch (e) { return toastErr(e); }
  phase.value = 'down'; secs.value = 0;
  t = setInterval(async () => {
    secs.value += 3;
    try {
      await hx('ping', {}, { timeout: 2500 });
      if (phase.value === 'up-wait') { phase.value = 'up'; clearInterval(t); }
    } catch (e) {
      if (e.kind === 'auth') { phase.value = 'up'; clearInterval(t); return; }
      phase.value = 'up-wait';
    }
    if (secs.value > 300) { clearInterval(t); phase.value = 'timeout'; }
  }, 3000);
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Yeniden Başlat') }}</h1></div></div>
  <div class="panel" style="max-width:560px">
    <template v-if="!phase">
      <p class="muted">{{ $t('Bir sorun yaşadığınızda ya da büyük bir değişiklikten sonra router’ı yeniden başlatabilirsiniz.') }}</p>
      <div class="actions"><button class="btn btn-dark" @click="reboot"><Power />{{ $t('Yeniden başlat') }}</button></div>
    </template>
    <div v-else-if="phase === 'up'" class="note ok"><CircleCheck />{{ $t('Router yeniden açıldı.') }} <a href="/" @click.prevent="relogin">{{ $t('Giriş yap') }}</a></div>
    <div v-else-if="phase === 'timeout'" class="note">{{ $t('Router 5 dakikadır yanıt vermiyor. Kabloları ve güç ışığını kontrol edin.') }}</div>
    <div v-else class="loading"><span class="spin" />{{ $t('Yeniden başlatılıyor…') }} {{ secs }} sn</div>
  </div>
</template>
