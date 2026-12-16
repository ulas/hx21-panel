<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { RotateCcw, Play, Square } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import { useLoad } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Toggle from '../ui/Toggle.vue';

const { data, loading, error, reload } = useLoad(async () => (await hx('services')).services);
const q = ref(''), busy = ref('');
const rows = computed(() => (data.value || []).filter((s) => !q.value || s.name.includes(q.value.toLowerCase())));
const CORE = ['network', 'firewall', 'dnsmasq', 'odhcpd', 'dropbear', 'uhttpd', 'rpcd', 'system', 'log', 'sysntpd', 'boot', 'done'];

async function act(s, action) {
  if (CORE.includes(s.name) && ['stop', 'disable'].includes(action) &&
    !(await ask({ title: $t('Temel servis'), text: $t('{0} temel bir sistem servisidir. Durdurmak bağlantıyı kesebilir.', s.name), okText: $t('Yine de yap'), danger: true }))) return;
  busy.value = s.name + action;
  try {
    const r = await hx('service_action', { name: s.name, action });
    if (r.ok === false) throw new Error($t('{0} {1} başarısız (kod {2})', s.name, action, r.code));
    toast(`${s.name}: ${{ start: $t('başlatıldı'), stop: 'durduruldu', restart: $t('yeniden başlatıldı'), enable: $t('açılışta çalışacak'), disable: $t('açılışta çalışmayacak') }[action]}`);
    reload();
  } catch (e) { toastErr(e); } finally { busy.value = ''; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Başlangıç||sayfa') }}</h1><p>/etc/init.d altındaki başlangıç betikleri.</p></div>
    <input class="inp right" v-model="q" :placeholder="$t('Servis ara')" :aria-label="$t('Servis ara')" style="max-width:240px" /></div>
  <Busy :loading="loading" :error="error">
    <div class="tbl-wrap">
      <table class="tbl">
        <thead><tr><th>{{ $t('Servis') }}</th><th>{{ $t('Durum') }}</th><th>{{ $t('Açılışta') }}</th><th></th></tr></thead>
        <tbody>
          <tr v-for="s in rows" :key="s.name">
            <td><b>{{ s.name }}</b></td>
            <td><span v-if="s.running === true" class="badge ok">{{ $t('çalışıyor') }}</span><span v-else-if="s.running === false" class="badge">durdu</span><span v-else class="muted small">—</span></td>
            <td><Toggle :model-value="s.enabled" @update:model-value="act(s, s.enabled ? 'disable' : 'enable')" :label="$t('Açılışta')" /></td>
            <td class="act">
              <button class="ibtn" :disabled="!!busy" @click="act(s, 'restart')" :title="$t('Yeniden başlat')" :aria-label="$t('Yeniden başlat')"><span v-if="busy === s.name + 'restart'" class="spin" /><RotateCcw v-else /></button>
              <button class="ibtn" :disabled="!!busy" @click="act(s, 'start')" :title="$t('Başlat')" :aria-label="$t('Başlat')"><Play /></button>
              <button class="ibtn" :disabled="!!busy" @click="act(s, 'stop')" :title="$t('Durdur')" :aria-label="$t('Durdur')"><Square /></button>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </Busy>
</template>
