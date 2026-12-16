<script setup>
// Etiketi içteki ilk form denetimine erişilebilir ad olarak bağlar (WCAG 1.3.1 / 4.1.2).
// help / uci verilirse etiketin yanında (i) simgesi çıkar; üzerine gelince açıklama görünür.
import { computed, onMounted, onUpdated, ref } from 'vue';
import { Info } from 'lucide-vue-next';
import { HELP } from '../lib/help';
const props = defineProps({ label: String, hint: String, error: String, help: String, uci: String, helpKey: String });
const box = ref(null);
function bind() {
  const el = box.value?.querySelector('input, select, textarea, button.tg');
  if (el && !el.getAttribute('aria-label')) el.setAttribute('aria-label', props.label);
}
onMounted(bind); onUpdated(bind);
const tip = computed(() => {
  const h = props.help || (props.helpKey && HELP[props.helpKey]) || '';
  if (!h && !props.uci) return '';
  return [h, props.uci ? `OpenWrt: ${props.uci}` : ''].filter(Boolean).join('\n\n');
});
</script>
<template>
  <div class="field">
    <label>{{ label }}<button v-if="tip" type="button" class="fhelp" :data-tip="tip" :aria-label="$t('{0} hakkında: {1}', label, tip)"><Info /></button></label>
    <div ref="box"><slot /><div v-if="error" class="ferr">{{ error }}</div><div v-else-if="hint" class="hint">{{ hint }}</div></div>
  </div>
</template>
