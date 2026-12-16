<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { RefreshCw } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { getCfg } from '../lib/cfg';
import { toast, toastErr, app } from '../lib/store';
import { useLoad, bytes, pct } from '../lib/util';
import { BOOLDEF } from '../lib/opts';
import Busy from '../ui/Busy.vue';
import CrudList from '../ui/CrudList.vue';

const { data, loading, error, reload } = useLoad(async () => {
  const [s, f] = await Promise.all([hx('storage'), app.caps?.block ? getCfg('fstab') : { sections: [] }]);
  return { ...s, fstab: f.sections || [] };
});
const devs = computed(() => (data.value?.blocks || []).map((b) => b.device));
const uuids = computed(() => (data.value?.blocks || []).filter((b) => b.uuid).map((b) => b.uuid));
const mountFields = computed(() => [
  BOOLDEF('enabled', $t('Bağla'), true),
  { key: 'uuid', label: 'UUID', datalist: () => uuids.value, hint: $t('UUID kullanmak en güvenlisidir (cihaz adı değişebilir)') },
  { key: 'device', label: $t('ya da cihaz'), datalist: () => devs.value, placeholder: '/dev/sda1' },
  { key: 'target', label: $t('Bağlama noktası'), placeholder: '/mnt/usb' },
  { key: 'fstype', label: $t('Dosya sistemi'), placeholder: 'otomatik' },
  { key: 'options', label: $t('Seçenekler'), placeholder: 'rw,noatime' },
  BOOLDEF('enabled_fsck', $t('Bağlamadan önce denetle')),
]);
const swapFields = computed(() => [BOOLDEF('enabled', $t('Açık'), true), { key: 'uuid', label: 'UUID', datalist: () => uuids.value }, { key: 'device', label: $t('ya da cihaz'), datalist: () => devs.value }]);
const mounting = ref(false);
async function mountAll() {
  mounting.value = true;
  try { const r = await hx('block_mount', {}, { timeout: 60000 }); if (!r.ok) throw new Error(r.output || $t('Bağlama başarısız')); toast($t('Bağlama noktaları yeniden bağlandı')); reload(); }
  catch (e) { toastErr(e); } finally { mounting.value = false; }
}
const swaps = computed(() => (data.value?.swaps || []).map((l) => l.trim().split(/\s+/)));
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Depolama') }}</h1><p>{{ $t('Disk kullanımı, takılı aygıtlar ve bağlama noktaları.') }}</p></div>
    <button v-if="app.caps?.block" class="btn btn-soft right" :disabled="mounting" @click="mountAll"><span v-if="mounting" class="spin" /><RefreshCw v-else />{{ $t('Tümünü yeniden bağla') }}</button></div>
  <Busy :loading="loading && !data" :error="error">
    <div v-if="data" class="stack" style="gap:28px">
      <div class="tbl-wrap" tabindex="0" role="region" :aria-label="$t('Tablo')"><table class="tbl">
        <thead><tr><th>{{ $t('Bağlama noktası') }}</th><th>{{ $t('Dosya sistemi') }}</th><th>{{ $t('Kullanım') }}</th><th>{{ $t('Boş') }}</th></tr></thead>
        <tbody><tr v-for="d in data.df" :key="d.mount + d.fs">
          <td><b>{{ d.mount }}</b></td><td class="mono small">{{ d.fs }}</td>
          <td style="min-width:180px"><div class="bar"><span :style="{ width: pct(d.used, d.total) + '%' }" /></div><span class="small">{{ bytes(d.used) }} / {{ bytes(d.total) }} (%{{ pct(d.used, d.total) }})</span></td>
          <td class="nowrap">{{ bytes(d.avail) }}</td></tr></tbody>
      </table></div>
      <div v-if="data.block">
        <h2>{{ $t('Takılı aygıtlar') }}</h2>
        <div class="tbl-wrap" tabindex="0" role="region" :aria-label="$t('Tablo')"><table class="tbl">
          <thead><tr><th>{{ $t('Aygıt') }}</th><th>{{ $t('Etiket') }}</th><th>UUID</th><th>{{ $t('Tür') }}</th><th>{{ $t('Bağlı') }}</th></tr></thead>
          <tbody><tr v-for="b in data.blocks" :key="b.device"><td class="mono">{{ b.device }}</td><td>{{ b.label || '—' }}</td><td class="mono small">{{ b.uuid || '—' }}</td><td>{{ b.type || '—' }}</td><td>{{ b.mount || '—' }}</td></tr>
            <tr v-if="!data.blocks.length"><td colspan="5" class="empty">{{ $t('Aygıt yok') }}</td></tr></tbody>
        </table></div>
      </div>
      <template v-if="data.block">
        <CrudList config="fstab" type="mount" :noun="$t('bağlama noktası')" :title="$t('Bağlama noktaları')" :sections="data.fstab" :fields="mountFields" toggle="enabled" wide
          :defaults="{ enabled: '1' }"
          :columns="[{ label: $t('Hedef'), value: (s) => s.target }, { label: $t('Aygıt'), value: (s) => s.uuid || s.device || s.label, mono: true, small: true }, { label: $t('Tür'), value: (s) => s.fstype || 'otomatik' }]" @changed="reload" />
        <CrudList config="fstab" type="swap" :noun="$t('takas alanı')" :title="$t('Takas (swap)')" :sections="data.fstab" :fields="swapFields" toggle="enabled"
          :defaults="{ enabled: '1' }" :columns="[{ label: $t('Aygıt'), value: (s) => s.uuid || s.device, mono: true }]" @changed="reload" />
      </template>
      <div v-if="swaps.length">
        <h2>{{ $t('Etkin takas alanları') }}</h2>
        <div class="tbl-wrap" tabindex="0" role="region" :aria-label="$t('Tablo')"><table class="tbl"><thead><tr><th>{{ $t('Aygıt') }}</th><th>{{ $t('Boyut') }}</th><th>{{ $t('Kullanılan') }}</th></tr></thead>
          <tbody><tr v-for="s in swaps" :key="s[0]"><td class="mono">{{ s[0] }}</td><td>{{ bytes(+s[2] * 1024) }}</td><td>{{ bytes(+s[3] * 1024) }}</td></tr></tbody></table></div>
      </div>
      <p v-if="!data.block" class="note">{{ $t('Bağlama noktalarını yönetmek için') }} <b>block-mount</b> {{ $t('paketi gerekir (Sistem › Paketler).') }}</p>
    </div>
  </Busy>
</template>
