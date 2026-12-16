<script setup>
import { t as $t } from '../lib/i18n';
import { ref } from 'vue';
import { Play } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { toastErr } from '../lib/store';

const tool = ref('ping'), host = ref('openwrt.org'), out = ref(''), busy = ref(false);
const TOOLS = [['ping', 'Ping'], ['ping6', 'Ping (IPv6)'], ['traceroute', 'Traceroute'], ['nslookup', $t('DNS sorgusu')]];
async function run() {
  busy.value = true; out.value = '';
  try { out.value = (await hx('diag', { tool: tool.value, host: host.value.trim() }, { timeout: 30000 })).output || $t('(çıktı yok)'); }
  catch (e) { toastErr(e); } finally { busy.value = false; }
}
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Tanılama') }}</h1><p>{{ $t('Router’ın kendisinden bağlantı testleri.') }}</p></div></div>
  <form class="row wrap" style="margin-bottom:14px" @submit.prevent="run">
    <div class="seg"><button type="button" v-for="t in TOOLS" :key="t[0]" :class="{ on: tool === t[0] }" @click="tool = t[0]">{{ t[1] }}</button></div>
    <input class="inp" v-model="host" :placeholder="$t('alan adı ya da IP')" :aria-label="$t('Hedef adres')" style="max-width:300px" />
    <button class="btn btn-primary" :disabled="busy"><span v-if="busy" class="spin" /><Play v-else />{{ $t('Çalıştır') }}</button>
  </form>
  <div v-if="busy" class="loading"><span class="spin" />{{ $t('Çalışıyor… (en fazla 20 sn)') }}</div>
  <pre v-if="out" class="logbox">{{ out }}</pre>
</template>
