<script setup>
import { t as $t } from '../lib/i18n';
defineProps({ loading: Boolean, error: String, text: { type: String, default: $t('Yükleniyor…') } });
import { TriangleAlert } from 'lucide-vue-next';
</script>
<template>
  <div v-if="error" class="note err"><TriangleAlert /><div>{{ error }}</div></div>
  <div v-else-if="loading" class="loading"><span class="spin" />{{ text }}</div>
  <slot v-else />
</template>
