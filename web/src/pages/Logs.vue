<script setup>
import { computed, ref, watch } from 'vue';
import { RefreshCw } from 'lucide-vue-next';
import { hx } from '../lib/api';
import { usePoll } from '../lib/util';
import Busy from '../ui/Busy.vue';
import Toggle from '../ui/Toggle.vue';

const src = ref('system'), n = ref(200), q = ref(''), auto = ref(false);
const lines = ref(null), err = ref('');
async function load() {
  try { lines.value = (await hx('logs', { lines: n.value, source: src.value })).lines; err.value = ''; }
  catch (e) { err.value = e.message; }
}
watch([src, n], load);
usePoll(async () => { if (auto.value || lines.value === null) await load(); }, 4000);
const shown = computed(() => (lines.value || []).filter((l) => !q.value || l.toLowerCase().includes(q.value.toLowerCase())).reverse());
</script>

<template>
  <div class="page-head"><div><h1>{{ $t('Günlükler') }}</h1><p>{{ $t('En yeni kayıt en üstte.') }}</p></div></div>
  <div class="row wrap" style="margin-bottom:14px">
    <div class="seg"><button :class="{ on: src === 'system' }" @click="src = 'system'">{{ $t('Sistem') }}</button><button :class="{ on: src === 'kernel' }" @click="src = 'kernel'">{{ $t('Çekirdek') }}</button></div>
    <select class="inp" v-model.number="n" style="width:auto" :aria-label="$t('Satır sayısı')"><option :value="100">{{ $t('100 satır') }}</option><option :value="200">{{ $t('200 satır') }}</option><option :value="500">{{ $t('500 satır') }}</option><option :value="1000">{{ $t('1000 satır') }}</option></select>
    <input class="inp" v-model="q" :placeholder="$t('Filtrele (ör. dnsmasq, error)')" :aria-label="$t('Filtre')" style="max-width:260px" />
    <label class="row small right">{{ $t('Otomatik yenile') }} <Toggle v-model="auto" :label="$t('Otomatik yenile')" /></label>
    <button class="btn btn-ghost" @click="load"><RefreshCw />{{ $t('Yenile') }}</button>
  </div>
  <Busy :loading="lines === null" :error="lines === null ? err : ''">
    <div class="logbox" tabindex="0" :aria-label="$t('Günlük kayıtları')"><div v-for="(l, i) in shown" :key="i">{{ l }}</div><div v-if="!shown.length" class="muted">{{ $t('Kayıt yok') }}</div></div>
  </Busy>
</template>
