<script setup>
import { ref } from 'vue';
import { Eye, EyeOff } from 'lucide-vue-next';
defineProps({ modelValue: String, placeholder: String, autocomplete: { type: String, default: 'new-password' } });
const emit = defineEmits(['update:modelValue']);
const show = ref(false);
</script>
<template>
  <div class="inp-group">
    <input class="inp" :type="show ? 'text' : 'password'" :value="modelValue" :placeholder="placeholder" :autocomplete="autocomplete" :aria-label="placeholder || $t('Parola')"
      @input="emit('update:modelValue', $event.target.value)" />
    <button type="button" class="icon-btn" @click="show = !show" :title="show ? $t('Gizle') : $t('Göster')"><EyeOff v-if="show" /><Eye v-else /></button>
  </div>
</template>
