<script setup>
import { X } from 'lucide-vue-next';
defineProps({ title: String, wide: Boolean, closable: { type: Boolean, default: true } });
const emit = defineEmits(['close']);
</script>
<template>
  <div class="overlay" @mousedown.self="emit('close')" @keydown.esc="emit('close')">
    <div class="modal" :style="wide ? 'max-width:760px' : ''" role="dialog" aria-modal="true">
      <div class="modal-h"><h2>{{ title }}</h2><button v-if="closable" class="icon-btn right" @click="emit('close')" :aria-label="$t('Kapat')"><X /></button></div>
      <div class="modal-b"><slot /></div>
      <div class="modal-f" v-if="$slots.footer"><slot name="footer" /></div>
    </div>
  </div>
</template>
