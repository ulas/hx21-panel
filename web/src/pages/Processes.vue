<script setup>
import { t as $t } from '../lib/i18n';
import { computed, ref } from 'vue';
import { Square, Skull } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toast, toastErr, ask } from '../lib/store';
import { usePoll, bytes } from '../lib/util';

const list = ref(null), q = ref(''), sort = ref('cpu');
let prev = null;
usePoll(async () => {
  const r = await hx('processes');
  const p = prev ? new Map(prev.processes.map((x) => [x.pid, x.cpu])) : new Map();
  const dt = prev ? Math.max(1, r.total - prev.total) : 0;
  for (const x of r.processes) x.pct = prev && p.has(x.pid) ? Math.max(0, ((x.cpu - p.get(x.pid)) / dt) * 100 * r.cpus) : 0;
  prev = r;
  list.value = r;
}, 3000);
const rows = computed(() => {
  const r = (list.value?.processes || []).filter((p) => !q.value || p.cmd.toLowerCase().includes(q.value.toLowerCase()) || String(p.pid) === q.value);
  return r.sort((a, b) => (sort.value === 'cpu' ? b.pct - a.pct || b.rss - a.rss : sort.value === 'mem' ? b.rss - a.rss : a.pid - b.pid));
});
const ST = { R: $t('çalışıyor'), S: 'uykuda', D: $t('G/Ç bekliyor'), Z: 'zombi', T: 'durduruldu', I: $t('boşta') };
async function kill(p, sig) {
  if (!(await ask({ title: sig === 9 ? $t('Zorla sonlandır') : $t('Sonlandır'), text: $t('{0} (PID {1}) {2} ile sonlandırılacak.', p.name, p.pid, sig === 9 ? 'SIGKILL' : 'SIGTERM'), okText: $t('Sonlandır'), danger: true }))) return;
  try { const r = await hx('proc_kill', { pid: p.pid, signal: sig }); if (!r.ok) throw new Error($t('Sinyal gönderilemedi')); toast($t('PID {0} sinyal aldı', p.pid)); }
  catch (e) { toastErr(e); }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('İşlemler') }}</h1><p>{{ $t('Çalışan süreçler ·') }} {{ list?.processes.length ?? '…' }} {{ $t('işlem · 3 sn\'de bir yenilenir') }}</p></div>
    <div class="row right" style="gap:8px">
      <select class="inp" v-model="sort" :aria-label="$t('Sırala')" style="width:auto"><option value="cpu">{{ $t('İşlemciye göre') }}</option><option value="mem">{{ $t('Belleğe göre') }}</option><option value="pid">{{ $t('PID\'e göre') }}</option></select>
      <input class="inp" v-model="q" :placeholder="$t('Süreç ara')" :aria-label="$t('Süreç ara')" style="max-width:200px" />
    </div></div>
  <div class="tbl-wrap">
    <table class="tbl">
      <thead><tr><th>PID</th><th>{{ $t('Komut') }}</th><th>{{ $t('Durum') }}</th><th>CPU</th><th>{{ $t('Bellek') }}</th><th></th></tr></thead>
      <tbody>
        <tr v-for="p in rows" :key="p.pid">
          <td class="mono">{{ p.pid }}</td>
          <td><b>{{ p.name }}</b><div class="small muted mono" style="max-width:520px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap" :title="p.cmd">{{ p.cmd }}</div></td>
          <td class="small">{{ ST[p.state] || p.state }}</td>
          <td class="nowrap">%{{ p.pct.toFixed(1) }}</td>
          <td class="nowrap">{{ p.rss ? bytes(p.rss) : '—' }}</td>
          <td class="act"><template v-if="p.pid > 1 && p.rss">
            <button class="ibtn" @click="kill(p, 15)" :title="$t('Sonlandır')" :aria-label="$t('Sonlandır')"><Square /></button>
            <button class="ibtn danger" @click="kill(p, 9)" :title="$t('Zorla sonlandır')" :aria-label="$t('Zorla sonlandır')"><Skull /></button></template></td>
        </tr>
      </tbody>
    </table>
  </div>
</template>
