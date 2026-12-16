<script setup>
import { ref, watch } from 'vue';
import { app } from '../lib/store';
import Modal from './Modal.vue';
const typed = ref('');
watch(() => app.confirm, () => { typed.value = ''; });
function close(v) { const c = app.confirm; app.confirm = null; c?.resolve(v); }
</script>
<template>
  <Modal v-if="app.confirm" :title="app.confirm.title" @close="close(false)">
    <p style="white-space:pre-line">{{ app.confirm.text }}</p>
    <div v-if="app.confirm.typed" style="margin-top:14px">
      <p class="small muted">{{ $t('Onaylamak için') }} <b>{{ app.confirm.typed }}</b> {{ $t('yazın:') }}</p>
      <input class="inp" v-model="typed" style="margin-top:6px" />
    </div>
    <template #footer>
      <button class="btn btn-ghost" @click="close(false)">{{ $t('Vazgeç') }}</button>
      <button class="btn" :class="app.confirm.danger ? 'btn-dark' : 'btn-primary'"
        :disabled="app.confirm.typed && typed !== app.confirm.typed" @click="close(true)">{{ app.confirm.okText }}</button>
    </template>
  </Modal>
</template>
