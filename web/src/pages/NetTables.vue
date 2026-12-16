<script setup>
import { computed, ref } from 'vue';
import { RefreshCw } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { useLoad, bytes } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Tabs from '../ui/Tabs.vue';

const tab = ref('routes');
const { data, loading, error, reload } = useLoad(() => hx('net_tables'));
const q = ref('');
const ct = computed(() => (data.value?.conntrack || []).filter((c) => !q.value || JSON.stringify(c).includes(q.value)));
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Ağ Tabloları') }}</h1><p>{{ $t('Etkin rotalar, ARP/komşu tabloları ve izlenen bağlantılar.') }}</p></div>
    <button class="btn btn-soft right" :disabled="loading" @click="reload"><span v-if="loading" class="spin" /><RefreshCw v-else />{{ $t('Yenile') }}</button></div>
  <Tabs v-model="tab" :tabs="[['routes', $t('Rotalar')], ['arp', $t('ARP / komşular')], ['ct', $t('Bağlantılar')]]" />
  <Busy :loading="loading && !data" :error="error">
    <template v-if="data">
      <div v-if="tab === 'routes'" class="stack">
        <div class="panel"><div class="panel-h"><h2>IPv4</h2></div><pre class="logbox" style="max-height:340px">{{ data.routes4.join('\n') || '—' }}</pre></div>
        <div class="panel"><div class="panel-h"><h2>IPv6</h2></div><pre class="logbox" style="max-height:340px">{{ data.routes6.join('\n') || '—' }}</pre></div>
      </div>
      <div v-if="tab === 'arp'" class="stack">
        <div class="tbl-wrap" tabindex="0" role="region" :aria-label="$t('Tablo')"><table class="tbl">
          <thead><tr><th>IPv4</th><th>MAC</th><th>{{ $t('Cihaz') }}</th></tr></thead>
          <tbody><tr v-for="a in data.arp" :key="a.ip + a.dev"><td class="mono">{{ a.ip }}</td><td class="mono">{{ a.mac }}</td><td>{{ a.dev }}</td></tr>
            <tr v-if="!data.arp.length"><td colspan="3" class="empty">{{ $t('Kayıt yok') }}</td></tr></tbody>
        </table></div>
        <div class="tbl-wrap" tabindex="0" role="region" :aria-label="$t('Tablo')"><table class="tbl">
          <thead><tr><th>IPv6</th><th>MAC</th><th>{{ $t('Cihaz') }}</th><th>{{ $t('Durum') }}</th></tr></thead>
          <tbody><tr v-for="a in data.neigh6" :key="a.ip + a.dev"><td class="mono small">{{ a.ip }}</td><td class="mono">{{ a.mac || '—' }}</td><td>{{ a.dev }}</td><td class="small">{{ a.state }}</td></tr>
            <tr v-if="!data.neigh6.length"><td colspan="4" class="empty">{{ $t('Kayıt yok') }}</td></tr></tbody>
        </table></div>
      </div>
      <template v-if="tab === 'ct'">
        <div class="row" style="margin-bottom:12px"><span class="muted small">{{ data.conntrack_total }} {{ $t('bağlantı') }}{{ data.conntrack_total > data.conntrack.length ? ` (ilk ${data.conntrack.length} gösteriliyor)` : '' }}</span>
          <input class="inp right" v-model="q" :placeholder="$t('IP ya da port süz')" :aria-label="$t('Bağlantı süz')" style="max-width:220px" /></div>
        <div class="tbl-wrap" tabindex="0" role="region" :aria-label="$t('Tablo')"><table class="tbl">
          <thead><tr><th>{{ $t('Protokol') }}</th><th>{{ $t('Kaynak') }}</th><th>{{ $t('Hedef') }}</th><th>{{ $t('Trafik') }}</th></tr></thead>
          <tbody><tr v-for="(c, i) in ct" :key="i">
            <td>{{ c.proto }} <span class="small muted">{{ c.family }}</span></td>
            <td class="mono small">{{ c.src }}<template v-if="c.sport">:{{ c.sport }}</template></td>
            <td class="mono small">{{ c.dst }}<template v-if="c.dport">:{{ c.dport }}</template></td>
            <td class="small nowrap">{{ c.bytes != null ? bytes(+c.bytes) : '—' }}</td></tr>
            <tr v-if="!ct.length"><td colspan="4" class="empty">{{ $t('Kayıt yok') }}</td></tr></tbody>
        </table></div>
      </template>
    </template>
  </Busy>
</template>
