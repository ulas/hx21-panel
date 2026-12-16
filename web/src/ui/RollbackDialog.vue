<script setup>
import { t as $t } from '../lib/i18n';
// Ağ ayarı değişince: N saniye içinde onaylanmazsa router eski ayarlara döner.
// (LuCI'deki "apply & rollback" güvenliği; GL arayüzünde yok.)
import { computed, onUnmounted, ref, watch } from 'vue';
import { ShieldCheck, Undo2, TriangleAlert } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { app, toast, toastErr } from '../lib/store';
import Modal from './Modal.vue';

const left = ref(0), online = ref(true), busy = ref(false);
let t1 = null, t2 = null;
const rb = app.rollback;

function stop() { clearInterval(t1); clearInterval(t2); t1 = t2 = null; }
watch(() => rb.open, (o) => {
  stop();
  if (!o) return;
  left.value = rb.seconds;
  t1 = setInterval(() => {
    left.value = Math.max(0, left.value - 1);
    if (left.value === 0) {
      stop(); rb.open = false; rb.pending = false;
      toast($t('Onaylanmadığı için eski ayarlar geri yüklendi'), 'err', 8000);
    }
  }, 1000);
  t2 = setInterval(async () => {
    if (rb.newIp) return; // yeni adreste onaylanacak
    try { await hx('ping', {}, { timeout: 3000 }); online.value = true; } catch { online.value = false; }
  }, 2500);
}, { immediate: true });
onUnmounted(stop);

const newUrl = computed(() => rb.newIp ? `${location.protocol}//${rb.newIp}${location.port ? ':' + location.port : ''}${location.pathname}` : '');

async function confirm() {
  busy.value = true;
  try { await hx('apply_confirm'); stop(); rb.open = false; rb.pending = false; toast($t('Değişiklik kalıcı hale getirildi')); }
  catch (e) { toastErr(e); } finally { busy.value = false; }
}
async function revert() {
  busy.value = true;
  try { await hx('apply_revert'); stop(); rb.open = false; rb.pending = false; toast($t('Eski ayarlar geri yükleniyor…')); }
  catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <Modal v-if="rb.open" :title="$t('Ağ değişikliği uygulanıyor')" :closable="false">
    <div class="stack">
      <template v-if="rb.newIp">
        <p>{{ $t('Router’ın yerel adresi') }} <b>{{ rb.newIp }}</b> {{ $t('olarak değişti. Bilgisayarınız yeni adresi alırken bağlantı kısa süre kopabilir.') }}</p>
        <p><b>{{ left }} saniye</b> içinde yeni adresten girip onaylayın; aksi halde eski ayarlar otomatik geri gelir.</p>
        <a class="btn btn-primary" :href="newUrl">{{ $t('Yeni adrese git:') }} {{ newUrl }}</a>
      </template>
      <template v-else>
        <p>{{ $t('Ayarlar uygulandı. Bağlantınız çalışıyorsa onaylayın.') }} <b>{{ left }} saniye</b> içinde onaylanmazsa
          eski ayarlar otomatik geri yüklenir; böylece yanlış bir ayar yüzünden router’a erişimi kaybetmezsiniz.</p>
        <div v-if="!online" class="note"><TriangleAlert />{{ $t('Router’a şu an ulaşılamıyor. Süre dolunca eski ayarlar geri gelecek.') }}</div>
      </template>
    </div>
    <template #footer>
      <button class="btn btn-ghost" :disabled="busy" @click="revert"><Undo2 />{{ $t('Geri al') }}</button>
      <button class="btn btn-primary" :disabled="busy || (!online && !rb.newIp)" @click="confirm"><ShieldCheck />{{ $t('Çalışıyor, onayla') }}</button>
    </template>
  </Modal>
</template>
